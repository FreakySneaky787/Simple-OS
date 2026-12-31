new_sandbox; helper_mocks   # this part's own $wt and dummies (01-sandbox.sh, #222)
clip_mocks
# ==== Power features: snapping, search, Do Not Disturb, backups, cleaner, dynamic wallpaper ====
for f in /usr/local/bin/simpleos-snap /usr/local/bin/simpleos-dnd /usr/local/bin/simpleos-picom \
         /usr/local/bin/simpleos-backup /usr/local/bin/simpleos-cleaner /usr/local/bin/simpleos-wallpaper-schedule \
         /usr/local/sbin/simpleos-backup-helper /usr/local/sbin/simpleos-cleaner-helper; do
    check "$f: syntax error (dash)" "sh -n $f"
    check "$f: syntax error (bash)" "bash -n $f"
done
for f in /usr/local/bin/simpleos-snap /usr/local/bin/simpleos-dnd /usr/local/bin/simpleos-backup \
         /usr/local/bin/simpleos-cleaner /usr/local/bin/simpleos-wallpaper-schedule; do
    check "$f: set -e/-u (aborts silently)" "! grep -qE '^[[:space:]]*set -[a-z]*[eu]' $f"
done
for t in find du df sort tr cut stat; do [ -e "$wt/sys/$t" ] || ln -s "$(command -v $t)" "$wt/sys/$t"; done

# ---- 1. Window snapping (simpleos-snap). Window/monitor model: border 1/1/30/1 px, work area 1920x1030
#      (taskbar), window client at 301,230 with 400x300 (frame 300,200 402x331); wmctrl -e moves the
#      model. MONS=dual: two monitors of 960 px each. WTYPE = window type, NOWIN = no active window
cat > "$wt/mock/xdotool" <<'MOCK'
#!/bin/sh
echo "xdotool $*" >> "$WT/xdo"
[ "$1" = getactivewindow ] && { [ -n "$NOWIN" ] && exit 1; echo 42; }
exit 0
MOCK
cat > "$wt/mock/xwininfo" <<'MOCK'
#!/bin/sh
set -- $(cat "$WT/geom" 2>/dev/null || echo "301 230 400 300")
printf '  Absolute upper-left X:  %s\n  Absolute upper-left Y:  %s\n  Width: %s\n  Height: %s\n' "$1" "$2" "$3" "$4"
MOCK
cat > "$wt/mock/xprop" <<'MOCK'
#!/bin/sh
echo "xprop $*" >> "$WT/xprop-calls"
for a do
    case "$a" in
        _NET_WM_WINDOW_TYPE) echo "_NET_WM_WINDOW_TYPE(ATOM) = ${WTYPE:-_NET_WM_WINDOW_TYPE_NORMAL}" ;;
        _NET_FRAME_EXTENTS)  echo "_NET_FRAME_EXTENTS(CARDINAL) = 1, 1, 30, 1" ;;
        _NET_WM_STATE)       if [ -e "$WT/max" ]; then echo "_NET_WM_STATE(ATOM) = _NET_WM_STATE_MAXIMIZED_VERT, _NET_WM_STATE_MAXIMIZED_HORZ"; else echo "_NET_WM_STATE(ATOM) ="; fi ;;
        _NET_WORKAREA)       echo "_NET_WORKAREA(CARDINAL) = 0, 0, 1920, 1030, 0, 0, 1920, 1030" ;;
    esac
done
exit 0
MOCK
cat > "$wt/mock/wmctrl" <<'MOCK'
#!/bin/sh
echo "wmctrl $*" >> "$WT/wm"
case "$*" in
    *"-b add,maximized"*)    touch "$WT/max" ;;
    *"-b remove,maximized"*) rm -f "$WT/max" ;;
    *" -e "*)
        IFS=, read -r grav x y w h <<EOF
$5
EOF
        echo "$((x + 1)) $((y + 30)) $w $h" > "$WT/geom" ;;
esac
exit 0
MOCK
# The display dummy (01-sandbox.sh) answers everything but --listactivemonitors – this part has its own sandbox since
# #222, so it makes it here (before, part 30 had made it in the shared one: the mv failed and stopped the hook)
display_mocks
mv "$wt/mock/xrandr" "$wt/xrandr-display"
cat > "$wt/mock/xrandr" <<MOCK
#!/bin/sh
if [ "\$1" = --listactivemonitors ]; then
    if [ "\$MONS" = dual ]; then printf 'Monitors: 2\n 0: +*L 960/254x1080/286+0+0  L\n 1: +R 960/254x1080/286+960+0  R\n'
    else printf 'Monitors: 1\n 0: +*Virtual-1 1920/508x1080/286+0+0  Virtual-1\n'; fi
    exit 0
fi
exec $wt/xrandr-display "\$@"
MOCK
chmod 0755 "$wt/mock/xdotool" "$wt/mock/xwininfo" "$wt/mock/xprop" "$wt/mock/wmctrl" "$wt/mock/xrandr"
# Several key presses in a row, fresh state; PREMAX = window maximized by hand before
printf '#!/bin/sh\nrm -rf "$HOME/.cache/simpleos-snap"\n[ -n "$PREMAX" ] && touch "$WT/max"\nfor a; do sh /usr/local/bin/simpleos-snap "$a"; done\n' > "$wt/snapseq"
chmod 0755 "$wt/snapseq"
SN=$wt/snapseq
hcase "$SN left" "Super+Left: left half above the taskbar" "" "" "" \
    'grep -qx "wmctrl -i -r 42 -b remove,maximized_vert,maximized_horz" $S/wm && grep -qx "wmctrl -i -r 42 -e 1,0,0,958,999" $S/wm'
hcase "$SN right" "Super+Right: right half" "" "" "" 'grep -qx "wmctrl -i -r 42 -e 1,960,0,958,999" $S/wm'
hcase "$SN right" "one xprop for the window per key press (type, frame, state – #216), plus the work area" "" "" "" \
    '[ "$(grep -c " -id 42 " $S/xprop-calls)" -eq 1 ] && grep -qx "xprop -id 42 _NET_WM_WINDOW_TYPE _NET_FRAME_EXTENTS _NET_WM_STATE" $S/xprop-calls'
hcase "$SN left right" "docked left + Super+Right: old size/position" "" "" "" \
    'tail -n 1 $S/wm | grep -qx "wmctrl -i -r 42 -e 1,300,200,400,300"'
hcase "$SN right right" "two monitors: docked right + Super+Right -> next monitor" "" "MONS=dual" "" \
    'grep -qx "wmctrl -i -r 42 -e 1,480,0,478,999" $S/wm && tail -n 1 $S/wm | grep -qx "wmctrl -i -r 42 -e 1,960,0,478,999"'
hcase "$SN left left" "two monitors: left at the edge stays left (second press does nothing)" "" "MONS=dual" "" \
    '[ "$(grep -c -- " -e " $S/wm)" -eq 1 ] && grep -qx "wmctrl -i -r 42 -e 1,0,0,478,999" $S/wm'
hcase "$SN up" "Super+Up: maximize" "" "" "" 'grep -qx "wmctrl -i -r 42 -b add,maximized_vert,maximized_horz" $S/wm'
hcase "$SN left up down" "docked, maximized, Super+Down: original size" "" "" "" \
    'tail -n 1 $S/wm | grep -qx "wmctrl -i -r 42 -e 1,300,200,400,300" && [ ! -e $S/max ]'
hcase "$SN down" "free window + Super+Down: minimize" "" "" "" 'grep -qx "xdotool windowminimize 42" $S/xdo && [ ! -e $S/wm ]'
hcase "$SN down" "maximized by hand + Super+Down: only unmaximize" "" "PREMAX=1" "" \
    'grep -q "remove,maximized" $S/wm && ! grep -q -- " -e " $S/wm && ! grep -q windowminimize $S/xdo'
hcase "$SN corner-down" "Super+Alt+Down: bottom left quarter" "" "" "" 'grep -qx "wmctrl -i -r 42 -e 1,0,515,958,484" $S/wm'
hcase "$SN corner-down corner-right corner-up" "Super+Alt: walk through the corners" "" "" "" \
    'sed -n "/ -e /p" $S/wm | sed -n 2p | grep -qx "wmctrl -i -r 42 -e 1,960,515,958,484" &&
     tail -n 1 $S/wm | grep -qx "wmctrl -i -r 42 -e 1,960,0,958,484"'
hcase "$SN left" "desktop/taskbar are not moved" "" "WTYPE=_NET_WM_WINDOW_TYPE_DESKTOP" "" '[ ! -e $S/wm ]'
hcase "$SN left" "no active window -> nothing" "" "NOWIN=1" "" '[ ! -e $S/wm ]'
hcase "$SN left" "wmctrl missing -> nothing, exit 0" "wmctrl" "" "" '[ ! -e $S/wm ]'
check "simpleos-snap: invalid direction accepted" "! sh /usr/local/bin/simpleos-snap sideways >/dev/null 2>&1"
for home in /etc/skel /home/simple; do
    rc=$home/.config/openbox/rc.xml
    for kc in 'XF86Search|/usr/local/bin/simpleos-search' 'W-space|/usr/local/bin/simpleos-search' 'A-F2|/usr/local/bin/simpleos-search' \
              'W-Left|/usr/local/bin/simpleos-snap left' 'W-Right|/usr/local/bin/simpleos-snap right' \
              'W-Up|/usr/local/bin/simpleos-snap up' 'W-Down|/usr/local/bin/simpleos-snap down' \
              'W-A-Left|/usr/local/bin/simpleos-snap corner-left' 'W-A-Right|/usr/local/bin/simpleos-snap corner-right' \
              'W-A-Up|/usr/local/bin/simpleos-snap corner-up' 'W-A-Down|/usr/local/bin/simpleos-snap corner-down'; do
        check "rc.xml: ${kc%%|*} does not start '${kc#*|}' in $home" \
              "grep -A1 'keybind key=\"${kc%%|*}\"' '$rc' | grep -qF '<command>${kc#*|}</command>'"
    done
    # Tapping Super: xcape sends its OWN key (XF86Search) instead of an artificial Super+Space
    check "autostart: tapping Super not decoupled (xcape -> XF86Search, left and right) in $home" \
          "grep -qx \"xcape -e 'Super_L=XF86Search;Super_R=XF86Search' &\" '$home/.config/openbox/autostart' &&
           ! grep -q 'Super_L|space' '$home/.config/openbox/autostart'"
    # Rofi always on top (also above fullscreen): Openbox rule + Rofi stays override-redirect (no -normal-window)
    check "rc.xml: Rofi rule (layer 'above') missing in $home" \
          "python3 -c 'import sys, xml.etree.ElementTree as E
ns = {\"o\": \"http://openbox.org/3.4/rc\"}
apps = E.parse(sys.argv[1]).getroot().find(\"o:applications\", ns)
r = [a for a in apps.findall(\"o:application\", ns) if a.get(\"class\") == \"Rofi\"]
assert r and r[0].findtext(\"o:layer\", namespaces=ns) == \"above\" and r[0].findtext(\"o:focus\", namespaces=ns) == \"yes\", r' '$rc'"
done
# Flyouts started by a click in the start menu arrive while the menu Rofi is still exiting ("Rofi already running",
# lock file) -> all Rofi launchers then try again instead of reporting "could not open"
# run with the Rofi dummy answering "Rofi is already running" once: sos_rofi (common.sh, the power menu), network info
# (its own loop) and the search window (Python) start Rofi again, no "could not open"
hcase "$P" "Rofi already running -> new attempt" "" "ROFI_AT=-dmenu:running" "-" '[ -e $S/grabbed ] && [ -s $S/rofi.0 ] && [ ! -s $S/notify ]'
hcase /usr/local/bin/simpleos-netinfo "Rofi already running -> new attempt" "" "NET=eth DISPLAY=:0 ROFI_AT=information</b>:running" "-" \
    '[ -e $S/grabbed ] && grep -q "^LAN IP" $S/rofi.0 && [ ! -s $S/notify ]'
rm -rf "${S:?}"; mkdir -p "$S"
$ENV -i HOME="$wt/home" WT="$S" PATH="$wt/mock:$wt/py:$wt/sys" ROFI_AT=search:running python3 /usr/local/bin/simpleos-search </dev/null >/dev/null 2>&1
check "Search: no new attempt on 'Rofi already running'" "[ -e $S/grabbed ] && grep -q -- '-show search' $S/rofi.args && [ ! -s $S/notify ]"
check "Rofi: -normal-window (then the always-on-top guarantee would no longer hold)" \
      "! grep -rqs -- '-normal-window' /usr/local/bin /usr/local/lib/simpleos /etc/skel/.config/tint2 /etc/skel/.config/openbox/menu.xml"

# ---- 2. Search (simpleos-search): Rofi script protocol directly (ROFI_RETV 0/1/2), apps from test launcher files
SR=/usr/local/bin/simpleos-search
check "simpleos-search: Python syntax error" "python3 -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' $SR"
check "simpleos-search: the start page (every Super tap) loads the calculator's or the fallback launcher's modules (#216)" \
      "env -i HOME=$wt/home PATH=/usr/bin:/bin ROFI_RETV=0 python3 -X importtime $SR 2>$wt/imports >/dev/null &&
       grep -q '| simpleos.desktop\$' $wt/imports && ! grep -qE '\| (ast|decimal|shlex)\$' $wt/imports"
rm -f "$wt/imports"
st=$wt/search
mkdir -p "$st/share/applications" "$st/home/Documents/.secret" "$st/home/Music" "$st/home/Projects/report-site" "$st/home/Pictures"
printf '[Desktop Entry]\nType=Application\nName=Calculator\nName[de]=Rechner\nKeywords=math;calc;\nIcon=accessories-calculator\nExec=galculator %%F\n' > "$st/share/applications/galculator.desktop"
printf '[Desktop Entry]\nType=Application\nName=Hidden Tool\nNoDisplay=true\nExec=x\n' > "$st/share/applications/hidden.desktop"
printf '[Desktop Entry]\nType=Application\nName=KDE Only\nOnlyShowIn=KDE;\nExec=x\n' > "$st/share/applications/kde.desktop"
printf '[Desktop Entry]\nType=Application\nName=Missing Tool\nTryExec=definitely-not-installed\nExec=x\n' > "$st/share/applications/missing.desktop"
touch "$st/home/Documents/report-2026.pdf" "$st/home/Documents/.secret/report-hidden.txt" "$st/home/Music/Report.mp3" \
      "$st/home/Pictures/Screenshot_2026-10-20_14-03-11.png"
printf '#!/bin/sh\necho "gtk-launch $*" > "$WT/opened"\n' > "$wt/mock/gtk-launch"
chmod 0755 "$wt/mock/gtk-launch"
srch() { rm -rf "${S:?}"; mkdir -p "$S"; $ENV -i HOME="$st/home" WT="$S" XDG_DATA_HOME="$st/none" XDG_DATA_DIRS="$st/share" \
         PATH="$wt/mock:$wt/py:$wt/sys" SIMPLEOS_SIGNED_IN= "$@" python3 $SR "${SARG:-x}" 2>/dev/null </dev/null | tr '\000\037' '|~' > "$S/out"; }
SARG=x srch ROFI_RETV=0
check "Search: start page without app/system commands or with hidden apps" \
      "grep -q '^Calculator|info~app:.*galculator.desktop~icon~accessories-calculator~meta~math calc' $S/out &&
       grep -q '^Shut down|info~sys:shutdown' $S/out && grep -q '^Lock|info~sys:lock' $S/out &&
       ! grep -qE 'Hidden Tool|KDE Only|Missing Tool' $S/out && grep -q 'no-custom~false' $S/out"
srch ROFI_RETV=0 LANG=de_DE.UTF-8
check "Search: app name not translated (LANG=de)" "grep -q '^Rechner|' $S/out"
# 1.1.2: every Control Center page is in the search as "… settings" and opens that page ("display settings" -> Display)
SARG=x srch ROFI_RETV=0
check "Search: Control Center pages missing (\"Display settings\" -> page display)" \
      "grep -q '^Display settings|info~cc:display~icon~video-display~meta~.*resolution.*einstellungen' $S/out &&
       grep -q '^Display settings|.*affichage.*paramètres' $S/out &&
       [ \$(grep -c '|info~cc:' $S/out) -eq \$(python3 -c '$PYLOAD; print(len(load(\"cc\", \"/usr/local/bin/simpleos-control-center\").PAGES))') ]"
# #217: one list of pages (simpleos/cc_pages.py) – the search had its own copy, and French search words were missing
check "Search: a settings entry names a page the Control Center does not have" \
      "python3 -c '$PYLOAD; import sys
cc = {k for k, _t, _i in load(\"cc\", \"/usr/local/bin/simpleos-control-center\").PAGES}
se = {k for k, *_ in load(\"se\", \"/usr/local/bin/simpleos-search\").SETTINGS}
sys.exit(0 if se == cc else 1)'"
printf '#!/bin/sh\necho "simpleos-control-center $*" > "$WT/opened"\n' > "$wt/mock/simpleos-control-center"; chmod 0755 "$wt/mock/simpleos-control-center"
SARG=x srch ROFI_RETV=1 ROFI_INFO=cc:display
check "Search: \"Display settings\" does not open Control Center → Display" "/bin/sleep 0.3; grep -qx 'simpleos-control-center display' $S/opened"
rm -f "$wt/mock/simpleos-control-center"
SARG="42 * 12" srch ROFI_RETV=2
check "Search: '42 * 12' + Enter does not calculate" "grep -q '^42 \\* 12 = 504|info~calc:504' $S/out && grep -q 'Enter copies the result' $S/out"
for c in '42*12=|42 * 12 = 504' '2^10|2 ^ 10 = 1024' '3,5*2|3,5 * 2 = 7' '(1+2)/3|(1 + 2) / 3 = 1' '10 % 3|10 % 3 = 1' \
         'sqrt(16)|sqrt(16) = 4' '6×7|6 × 7 = 42' '8÷2|8 ÷ 2 = 4' '-3+4|-3 + 4 = 1' \
         '(-8)^(1/3)|(-8)^(1/3) – no result' '2**3|2 ^ 3 = 8' '7//2|7 // 2 = 3' 'round(2.5)|round(2.5) = 3' \
         'sqrt(-1)|sqrt(-1) – no result' 'ln(0)|ln(0) – no result' 'round(1234,-2)|round(1234, -2) = 1200' \
         '10-2|10 - 2 = 8' '10 - 2 - 3|10 - 2 - 3 = 5' '2026-1|2026 - 1 = 2025'; do
    check "Calculator: '${c%%|*}' does not give '${c#*|}'" "[ \"\$(python3 $SR --calc '${c%%|*}')\" = '${c#*|}' ]"
done
# #82: dates and phone numbers are searched for, not subtracted
for c in "__import__('os').system('true')" 'report' '2**99999' 'open(1)' '9-' '2026-10-20' '2026-10' '079-123-45-67' \
         'Screenshot_2026-10-20'; do
    check "Calculator: '$c' evaluated as a calculation" "! python3 $SR --calc \"$c\" >/dev/null 2>&1"
done
# "1,000" is one thousand outside decimal-comma languages, "3,5" stays 3.5; German keeps the decimal comma
check "Calculator: '1,000+5' in English" "[ \"\$(env -u LC_ALL -u LC_NUMERIC LANG=en_US.UTF-8 python3 $SR --calc '1,000+5')\" = '1,000 + 5 = 1005' ]"
check "Calculator: '1,000+5' in German (decimal comma)" "[ \"\$(env -u LC_ALL -u LC_NUMERIC LANG=de_DE.UTF-8 python3 $SR --calc '1,000+5')\" = '1,000 + 5 = 6' ]"
# #147: commas between function arguments, German thousands dots, the result with a decimal comma in German
for c in 'en_US|round(3.14159,2)|round(3.14159,2) = 3.14' 'en_US|max(1,2)|max(1,2) = 2' 'en_US|min(4, 2)|min(4, 2) = 2' \
         'en_US|3,5*2|3,5 * 2 = 7' 'en_US|round(1234,-2)|round(1234, -2) = 1200' 'en_US|max(1,234)|max(1,234) = 234' \
         'en_US|min(10,500)|min(10,500) = 10' 'en_US|sqrt(1,000,000)|sqrt(1,000,000) = 1000' \
         'de_DE|1.234,5+1|1.234,5 + 1 = 1235,5' 'de_DE|1.000+1|1.000 + 1 = 1001' 'de_DE|round(3,14159; 2)|round(3,14159; 2) = 3,14' \
         'de_DE|round(3,14159, 2)|round(3,14159, 2) = 3,14' 'de_DE|round(3.14159,2)|round(3.14159,2) = 3,14' \
         'de_DE|round(2,5)|round(2,5) = 3' 'de_DE|max(1,2)|max(1,2) = 2' 'de_DE|1.5+1|1.5 + 1 = 2,5' 'de_DE|0.125*8|0.125 * 8 = 1' \
         'de_DE|round(1.125,2)|round(1.125,2) = 1,13' 'de_DE|round(1.125, 2)|round(1.125, 2) = 1,13' \
         'fr_FR|max(1.500,2)|max(1.500,2) = 2' 'de_DE|max(1,5; 2)|max(1,5; 2) = 2' 'fr_FR|min(3,5, 4)|min(3,5, 4) = 3,5' \
         'de_DE|round(1.234,5; 1)|round(1.234,5; 1) = 1234,5' 'de_DE|max(1.000; 5)|max(1.000; 5) = 1000' \
         'de_DE|2*1.000|2 * 1.000 = 2000'; do
    l=${c%%|*}; r=${c#*|}; e=${r%%|*}; want=${r#*|}
    check "Calculator ($l): '$e' does not give '$want'" "[ \"\$(env -u LC_ALL -u LC_NUMERIC LANG=$l.UTF-8 python3 $SR --calc '$e')\" = '$want' ]"
done
check "Calculator: division by zero without an understandable message" "python3 $SR --calc '1/0' | grep -q \"can't divide by zero\""
for c in '9^999*9^999*9^999*9^999*9^999' '((9^999)^999)^999'; do
    check "Calculator: '$c' crashes or calculates forever instead of 'too large'" "timeout 5 python3 $SR --calc '$c' | grep -q 'the number is too large'"
done
SARG="9^999*9^999*9^999*9^999*9^999" srch ROFI_RETV=2
check "Search: a huge calculation crashes the window" "grep -q 'too large|info~back:' $S/out"
# Power actions go through simpleos-powermenu --run (#220) – started on its own, so wait for its result
SARG=x srch ROFI_RETV=1 ROFI_INFO=sys:sleep SIMPLEOS_LIVE=1
check "Search: Sleep locks in the live session (password unknown)" "waitfor $S/power && sleep 0.3 && [ \"\$(cat $S/power)\" = 'systemctl suspend' ]"
SARG=x srch ROFI_RETV=1 ROFI_INFO=sys:lock SIMPLEOS_LIVE=1
check "Search: Lock in the live session locks (password unknown, #220)" \
      "waitfor $S/notify && grep -q 'not locked in Live Mode' $S/notify && [ ! -e $S/power ]"
SARG=report srch ROFI_RETV=2
check "Search: file search wrong (hidden folders, order: folders, then files; count)" \
      "grep -q '3 files and folders matching' $S/out && ! grep -q report-hidden $S/out &&
       sed -n 5p $S/out | grep -q '^report-site   —   ~/Projects|.*~icon~folder' &&
       sed -n 6p $S/out | grep -q '^report-2026.pdf   —   ~/Documents|info~file:.*~icon~application-pdf' &&
       sed -n 7p $S/out | grep -q '^Report.mp3   —   ~/Music|' && tail -n 1 $S/out | grep -q '^Back|info~back:'"
SARG=site srch ROFI_RETV=2
check "Search: folder not found" "grep -q '^report-site   —   ~/Projects|.*~icon~folder' $S/out"
SARG=2026-10-20 srch ROFI_RETV=2
check "Search: a date is calculated instead of finding today's screenshot (#82)" \
      "grep -q '^Screenshot_2026-10-20_14-03-11.png   —   ~/Pictures|' $S/out && ! grep -q 'calc:' $S/out"
SARG=zzzqqq srch ROFI_RETV=2
check "Search: nothing found without a hint" "grep -q 'Nothing found for' $S/out"
SARG=x srch ROFI_RETV=1 ROFI_INFO=calc:504
check "Search: result not copied" "[ \"\$(cat $S/xclip.in 2>/dev/null)\" = 504 ]"
SARG=Calculator srch ROFI_RETV=1 "ROFI_INFO=app:$st/share/applications/galculator.desktop"
check "Search: app not started via gtk-launch" "waitfor $S/opened && grep -qx 'gtk-launch galculator.desktop' $S/opened"
SARG=x srch ROFI_RETV=1 "ROFI_INFO=file:$st/home/Projects/report-site"
check "Search: folder not opened in the file manager" "waitfor $S/opened && grep -qx 'thunar $st/home/Projects/report-site' $S/opened"
SARG=x srch ROFI_RETV=1 "ROFI_INFO=file:$st/home/Music/Report.mp3"
check "Search: file not opened with the default app" "waitfor $S/opened && grep -qx 'xdg-open $st/home/Music/Report.mp3' $S/opened"
# #245: a name that is not valid UTF-8 (FAT stick, old ZIP) ended the list with a traceback; it is shown with "�" and
# opened by its exact bytes (filehex:). "&" in the typed text emptied Rofi's message line (Pango markup). The hit or
# time limit no longer ends in a plain "Nothing found".
mkdir -p "$st/home/Downloads" "$st/home/Bulk"
bad=$(printf '%s/home/Downloads/M\374nchen.zip' "$st")
: > "$bad"
badhex=$(printf '%s' "$bad" | od -An -tx1 | tr -d ' \n')
SARG=nchen srch ROFI_RETV=2
check "Search: a file name that is not UTF-8 breaks the list (#245)" \
      "grep -q '^M�nchen.zip   —   ~/Downloads|info~filehex:$badhex~icon~package-x-generic' $S/out &&
       grep -q '^Back|info~back:' $S/out"
SARG=x srch ROFI_RETV=1 "ROFI_INFO=filehex:$badhex"
check "Search: a file name that is not UTF-8 is not opened by its exact name (#245)" \
      "waitfor $S/opened && [ \"\$(cat $S/opened)\" = \"xdg-open $bad\" ]"
SARG='R&D <b>' srch ROFI_RETV=2
check "Search: '&' or '<' in the search text not escaped in Rofi's message (#245)" \
      "grep -q 'message~Nothing found for “R&amp;D &lt;b&gt;” in your files\$' $S/out"
check "Search: says the search stopped early although it did not (#245)" "! grep -q 'Search stopped early' $S/out"
i=0; while [ $i -lt 200 ]; do : > "$st/home/Bulk/many-$i"; i=$((i + 1)); done
SARG=many- srch ROFI_RETV=2
check "Search: the hit limit ends the search without saying so (#245)" \
      "grep -q 'message~.*files and folders matching “many-” · Enter opens · Search stopped early – not every folder was searched\$' $S/out"
i=0; while [ $i -lt 70 ]; do : > "$st/home/Bulk/some-$i"; i=$((i + 1)); done
SARG=some- srch ROFI_RETV=2
check "Search: 70 files found, 60 shown – the header says 60 and nothing about the rest (#274)" \
      "grep -q 'message~70 files and folders matching “some-” · Enter opens · Showing the best 60\$' $S/out && [ \$(grep -c 'info~file:' $S/out) -eq 60 ]"
nl=$(printf 'line\nbreak.txt'); : > "$st/home/Downloads/$nl"
nlhex=$(printf '%s' "$st/home/Downloads/$nl" | od -An -tx1 | tr -d ' \n')
SARG=break srch ROFI_RETV=2
check "Search: a file with a line break in its name cannot be opened (#274)" \
      "grep -q '^line break.txt   —   ~/Downloads|info~filehex:$nlhex~icon' $S/out"
rm -rf "$st/home/Bulk" "$st/home/Downloads"
SARG="Shut down" srch ROFI_RETV=1 ROFI_INFO=sys:shutdown
check "Search: 'Shut down' without asking" "grep -q '^Shut down now|info~do:shutdown' $S/out && grep -q '^Cancel|info~back:' $S/out && [ ! -e $S/power ]"
check "Search: 'Shut down' without 'Save your work first'" "grep -q 'Save your work first' $S/out"
SARG=x srch ROFI_RETV=1 ROFI_INFO=do:shutdown
check "Search: confirmed shutdown not carried out" "waitfor $S/power && sleep 0.3 && grep -qx 'systemctl poweroff' $S/power"
SARG=x srch ROFI_RETV=1 ROFI_INFO=sys:lock SIMPLEOS_LIVE=0
check "Search: Lock not immediate" "waitfor $S/power && sleep 0.3 && grep -qx 'dm-tool lock' $S/power"
check "Search: own copy of the power checks instead of simpleos-powermenu --run (#220)" \
      "python3 -B -c \"$PYLOAD; s = load('s', '$SR'); ran = []; s.spawn = lambda cmd, *a, **k: ran.append(cmd) or True; s.run_system('restart')
assert ran == [['/usr/local/bin/simpleos-powermenu', '--run', 'restart']], ran\" && ! grep -qE 'def signed_in_others|\"loginctl\"|\"systemctl\"' $SR"
rm -rf "${S:?}"; mkdir -p "$S"
$ENV -i HOME="$st/home" WT="$S" PATH="$wt/mock:$wt/py:$wt/sys" python3 $SR </dev/null >/dev/null 2>&1
check "Search: Rofi not started in script mode" \
      "grep -q -- '-show search -modi search:/usr/local/bin/simpleos-search -show-icons' $S/rofi.args"
rm -rf "${S:?}"; mkdir -p "$S"
$ENV -i HOME="$st/home" WT="$S" PATH="$wt/py:$wt/sys" python3 $SR </dev/null >/dev/null 2>&1
check "Search: crash without rofi" "$ENV -i HOME=$st/home PATH=$wt/py:$wt/sys python3 $SR </dev/null >/dev/null 2>&1"

# ---- 3. Do Not Disturb (replaces the former Game Mode): pause dunst – the "is on" message must come BEFORE the pause;
#      window effects (picom) off only with "--no-effects on" and only back on if DND had stopped them
printf '#!/bin/sh\necho "simpleos-picom $*" >> "$WT/picom"\n[ "$1" = --running ] && exit ${PICOM_DOWN:-0}\nexit 0\n' > "$wt/mock/simpleos-picom"
printf '#!/bin/sh\necho "dunstctl $* notified=$(grep -c "is on" "$WT/notify" 2>/dev/null)" >> "$WT/dunst"\n' > "$wt/mock/dunstctl"
chmod 0755 "$wt/mock/simpleos-picom" "$wt/mock/dunstctl"
DND=/usr/local/bin/simpleos-dnd
DS=$wt/home/.config/simpleos/dnd-on    # 1.1.2 (#135): kept over signing out and restarts
DSP=$wt/home/.cache/simpleos-dnd.panel  # pid of the taskbar indicator (XDG_RUNTIME_DIR, here its fallback)
DSET=$wt/home/.config/simpleos/dnd
rm -f "$DS" "$DSET"
hcase "$DND --on" "on: message, then notifications paused, effects stay (default)" "" "" "" \
    'grep -q "Do Not Disturb is on" $S/notify && grep -qx "dunstctl set-paused true notified=1" $S/dunst &&
     ! grep -qs -- "--stop" $S/picom && grep -qx "picom=0" '"$DS"' && [ ! -e $S/pkexec ]'
hcase "$DND --status" "status on" "" "" "" '[ "$(cat $S/out)" = on ]'
hcase "$DND --on" "already on -> hint, no second pause" "" "" "" 'grep -q "already on" $S/notify && [ ! -e $S/dunst ]'
hcase "$DND --off" "off: notifications back on, effects untouched" "" "" "" \
    'grep -qxE "dunstctl set-paused false notified=0?" $S/dunst && ! grep -qs -- "--start" $S/picom &&
     grep -q "Do Not Disturb is off" $S/notify && [ ! -e '"$DS"' ]'
hcase "$DND --status" "status off" "" "" "" '[ "$(cat $S/out)" = off ]'
hcase "$DND --no-effects on" "save the effects option" "" "" "" '[ "$(cat '"$DSET"')" = effects=off ]'
hcase "$DND --no-effects status" "read the effects option" "" "" "" '[ "$(cat $S/out)" = on ]'
hcase "$DND --toggle" "toggle on with --no-effects: picom off" "" "" "" \
    'grep -qx "simpleos-picom --stop" $S/picom && grep -qx "picom=1" '"$DS"' && grep -q "set-paused true" $S/dunst'
hcase "$DND --toggle" "toggle off: picom back on" "" "" "" \
    'grep -qx "simpleos-picom --start" $S/picom && grep -q "set-paused false" $S/dunst && [ ! -e '"$DS"' ]'
hcase "$DND --on" "picom was not running -> stays off" "" "PICOM_DOWN=1" "" '! grep -qs -- "--stop" $S/picom && grep -qx "picom=0" '"$DS"
hcase "$DND --off" "picom was not running -> do not start" "" "" "" '! grep -qs -- "--start" $S/picom'
hcase "$DND --no-effects off" "reset the effects option" "" "" "" '[ ! -e '"$DSET"' ]'
check "DND: unknown option not rejected (exit 2)" "HOME=$wt/home $DND --bogus >/dev/null 2>&1; [ \$? -eq 2 ]"
rm -f "$DS" "$DSET"
# Taskbar indicator: one line per change (icon when on, empty when off), ends with the parent process (tint2)
# #130: tint2 does not end its executors' process groups when the X server goes away – both indicators end with the
# session's X connection themselves (xprop -spy, then kill 0)
# (sos_panel_guard in common.sh, #214). The real indicators, the X connection "closes" at once (an xprop dummy that
# ends right away): the whole process group must end. In its own group (setsid), or "kill 0" would end this hook
mkdir -p "$wt/pg"; printf '#!/bin/sh\nexit 0\n' > "$wt/pg/xprop"; chmod 0755 "$wt/pg/xprop"
for f in /usr/local/bin/simpleos-dnd /usr/local/bin/simpleos-volume; do
    check "$f --panel: stays after signing out (no watcher on the X connection, #130)" \
          "t0=\$(date +%s); env HOME=$wt/home XDG_RUNTIME_DIR= DISPLAY=:0 PATH=$wt/pg:\$PATH timeout 8 setsid sh -c '$f --panel >/dev/null 2>&1; /bin/sleep 6; exit 0';
           rc=\$?; [ \$rc -ne 0 ] && [ \$rc -ne 124 ] && [ \$((\$(date +%s) - t0)) -le 3 ]"
done
check "DND taskbar: icon/change/end wrong (woken by SIGUSR1, no polling)" \
      "rm -f $DS; ( HOME=$wt/home XDG_RUNTIME_DIR= timeout 6 $DND --panel > $wt/dndpanel ) & p=\$!;
       /bin/sleep 1.3; touch $DS; kill -USR1 \$(cat $DSP); /bin/sleep 1.5; rm -f $DS; kill -USR1 \$(cat $DSP); /bin/sleep 1.5; kill \$p 2>/dev/null; wait \$p 2>/dev/null;
       [ \"\$(sed -n 1p $wt/dndpanel)\" = '' ] && sed -n 2p $wt/dndpanel | grep -q \"font_desc='FontAwesome 11'\" &&
       [ \"\$(sed -n 3p $wt/dndpanel)\" = '' ] && [ \$(wc -l < $wt/dndpanel) -eq 3 ]"
rm -f "$wt/dndpanel" "$DS"
# #135: a new session (sign-in, restart) with DND on: the indicator pauses the new dunst again and, with
# "--no-effects on", stops picom again (dunst answers only after its start: a few tries)
mkdir -p "$wt/dndmock"
cat > "$wt/dndmock/dunstctl" <<'MOCK'
#!/bin/sh
echo "dunstctl $*" >> "$WT/dunst"
case "$1" in
    set-paused) [ -e "$WT/dunst-up" ] || { touch "$WT/dunst-up"; exit 1; } ;;   # first try: dunst not there yet
    is-paused) grep -qx "dunstctl set-paused true" "$WT/dunst" && [ -e "$WT/dunst-up" ] && echo true || echo false ;;
esac
exit 0
MOCK
printf '#!/bin/sh\necho "simpleos-picom $*" >> "$WT/picom"\n[ "$1" = --running ] && exit ${PICOM_DOWN:-0}\nexit 0\n' > "$wt/dndmock/simpleos-picom"
chmod 0755 "$wt/dndmock/"*
echo effects=off > "$DSET"
echo picom=0 > "$DS"   # DND on (the state of 1.1.1 taken over did this before #219)
rm -rf "$wt/dndS"; mkdir -p "$wt/dndS"
check "DND taskbar: after signing in with DND on, dunst is not paused again / picom not stopped again (#135)" \
      "( HOME=$wt/home XDG_RUNTIME_DIR= WT=$wt/dndS PATH=$wt/dndmock:\$PATH timeout 5 $DND --panel > $wt/dndpanel ) & p=\$!;
       /bin/sleep 3.5; kill \$p 2>/dev/null; wait \$p 2>/dev/null;
       [ \$(grep -c 'set-paused true' $wt/dndS/dunst) -eq 2 ] && grep -qx 'dunstctl is-paused' $wt/dndS/dunst &&
       grep -qx 'simpleos-picom --stop' $wt/dndS/picom && grep -qx picom=1 $DS &&
       sed -n 1p $wt/dndpanel | grep -q \"font_desc='FontAwesome 11'\""
rm -f "$DS" "$DSET" "$wt/dndpanel"; rm -rf "$wt/dndS"
check "DND taskbar: with DND off the indicator touches neither dunst nor picom" \
      "mkdir -p $wt/dndS; ( HOME=$wt/home XDG_RUNTIME_DIR= WT=$wt/dndS PATH=$wt/dndmock:\$PATH timeout 2 $DND --panel >/dev/null ) ;
       [ ! -e $wt/dndS/dunst ] && [ ! -e $wt/dndS/picom ]"
rm -rf "$wt/dndS" "$wt/dndmock" "$wt/dndrun"
# Parent process (otherwise tint2) ends after 1 s -> the indicator ends by itself (no orphaned long-running process)
sh -c "HOME=$wt/home SIMPLEOS_DND_NAP=1 $DND --panel >/dev/null 2>&1 & echo \$! > $wt/dndpid; /bin/sleep 1"
/bin/sleep 2.5
check "DND taskbar: keeps running after tint2 has ended" "! kill -0 \$(cat $wt/dndpid) 2>/dev/null"
kill "$(cat "$wt/dndpid")" 2>/dev/null || true; rm -f "$wt/dndpid"
check "DND taskbar: wakes up more often than once an hour without a change (#215; it ends through sos_panel_guard)" \
      "grep -qF 'sleep \"\${SIMPLEOS_DND_NAP:-3600}\" &' $DND"
# Game Mode completely replaced: no script, no governor helper, no passwordless polkit action, no texts
check "DND: launcher missing/wrong" \
      "grep -qx 'Name=Do Not Disturb' /usr/share/applications/simpleos-dnd.desktop && grep -qx 'Exec=/usr/local/bin/simpleos-dnd --toggle' /usr/share/applications/simpleos-dnd.desktop"
# #68: user accounts – root helper (test mode: own passwd/group, commands only printed), polkit action, CC page
UH=/usr/local/sbin/simpleos-users-helper
UPOL=/usr/share/polkit-1/actions/org.simpleos.users.policy
check "Users: helper missing/syntax error or polkit action wrong" \
      "[ -x $UH ] && sh -n $UH && python3 -c 'import sys, xml.etree.ElementTree as E
a = E.parse(sys.argv[1]).getroot().find(\"action\")
assert a.get(\"id\") == \"org.simpleos.users\" and a.find(\"annotate\").text == \"/usr/local/sbin/simpleos-users-helper\"
assert a.find(\"defaults\").findtext(\"allow_active\") == \"auth_admin_keep\"' $UPOL"
ue=$(mktemp -d)
mkdir -p "$ue/lightdm/lightdm.conf.d"
printf 'root:x:0:0:root:/root:/bin/bash\nlightdm:x:110:115::/var/lib/lightdm:/bin/false\npax:x:1000:1000:Pax,,,:/home/pax:/bin/bash\nanna:x:1001:1001:Anna:/home/anna:/bin/bash\nsvc:x:1002:1002::/home/svc:/usr/sbin/nologin\n' > "$ue/passwd"
printf 'root:x:0:\nsudo:x:27:pax\naudio:x:29:pax\nlpadmin:x:113:pax\npax:x:1000:\nanna:x:1001:\n' > "$ue/group"
printf 'UID_MIN 1000\nUID_MAX 60000\n' > "$ue/login.defs"
printf '[Seat:*]\nautologin-user=pax\n' > "$ue/lightdm/lightdm.conf"
uh() { env SIMPLEOS_USERS_TEST=1 SIMPLEOS_USERS_ETC="$ue" SIMPLEOS_USERS_CALLER=pax "$@" > "$ue/out" 2>&1; }
check "Users: new account not created with its groups (password via stdin, never on the command line)" \
      "echo secret | uh $UH --create bob 'Bob Müller' standard && grep -qx 'RUN: adduser --quiet --disabled-password --comment Bob Müller bob' $ue/out &&
       grep -qx 'RUN: chpasswd (bob)' $ue/out && grep -qx 'RUN: adduser --quiet bob audio' $ue/out && ! grep -q 'bob sudo' $ue/out && ! grep -q secret $ue/out"
check "Users: an administrator not put into sudo" "echo secret | uh $UH --create carl Carl admin && grep -qx 'RUN: adduser --quiet carl sudo' $ue/out"
for c in "6|--create anna Anna standard" "2|--create Bob Bob standard" "2|--create bob Bob:x standard" "3|--delete pax remove" \
         "2|--delete svc remove" "2|--delete root remove" "3|--admin pax off" "2|--autologin svc" "2|--picture anna /etc/hostname" \
         "2|--frobnicate anna"; do
    check "Users: '${c#*|}' not refused with exit ${c%%|*}" "echo pw | uh $UH ${c#*|}; [ \$? -eq ${c%%|*} ]"
done
check "Users: the last administrator can be demoted by someone else" "env SIMPLEOS_USERS_TEST=1 SIMPLEOS_USERS_ETC=$ue SIMPLEOS_USERS_CALLER=anna $UH --admin pax off >/dev/null 2>&1; [ \$? -eq 3 ]"
check "Users: the processes a signed-out account left behind are not ended before deleting it – userdel refuses (#172)" \
      "uh $UH --delete anna keep && grep -qx 'RUN: end the processes of anna' $ue/out"
check "Users: a session that is closing (signed out, KillUserProcesses=no) counts as signed in (#172)" \
      "sed -n '/^signed_in() {/,/^}/p' $UH | grep -q 'active|online' && ! sed -n '/^signed_in() {/,/^}/p' $UH | grep -q pgrep"
check "Users: a signed-in account deleted" "env SIMPLEOS_USERS_SIGNED_IN=anna SIMPLEOS_USERS_TEST=1 SIMPLEOS_USERS_ETC=$ue SIMPLEOS_USERS_CALLER=pax $UH --delete anna keep >/dev/null 2>&1; [ \$? -eq 5 ]"
check "Users: delete keeps the home folder unless asked / kept folder still open to the next account with the same ID" "uh $UH --delete anna keep && grep -qx 'RUN: deluser --quiet anna' $ue/out && grep -qx 'RUN: chown -R root:root /home/anna' $ue/out && grep -qx 'RUN: chmod 0700 /home/anna' $ue/out && uh $UH --delete anna remove && grep -qx 'RUN: deluser --quiet --remove-home anna' $ue/out && ! grep -q 'RUN: chown' $ue/out"
check "Users: automatic sign-in does not take the installer's line in lightdm.conf out of the way" \
      "uh $UH --autologin anna && grep -q '^RUN: sed -i -E .*autologin-user' $ue/out && grep -q 'RUN: write .*50-simpleos-autologin.conf autologin-user=anna' $ue/out"
check "Control Center → Users: accounts, administrators or automatic sign-in read wrong" \
      "env SIMPLEOS_USERS_ETC=$ue python3 -c \"$PYLOAD; c = load('c', '/usr/local/bin/simpleos-control-center')
u = c.users_list(); assert [(x['name'], x['full'], x['admin']) for x in u] == [('anna', 'Anna', False), ('pax', 'Pax', True)], u
assert c.autologin_user() == 'pax'
assert c.suggest_username('Jürgen Müller') == 'juergen' and c.suggest_username('Anna', {'anna'}) == 'anna2'
assert c.valid_username('anna') and not c.valid_username('Anna') and not c.valid_fullname('a:b')
assert c.password_message('passwd: Authentication token manipulation error') == 'The current password is wrong.'
assert ('users', 'Users', 'system-users') in c.PAGES and c.ALIASES['accounts'] == 'users'\" 2>/dev/null"
# #150: a destroyed Gtk.Entry returns "" – the passwords must be read before the dialog is destroyed
# #150 (password read after the dialog is destroyed): a rule for every module, part 40 (#259)
# #242: what close_then() stores runs after d.destroy() – a widget read in it gets "" / None ("Save" for the full name
# did nothing). Every action handed to close_then must get its values as arguments (lambda full=entry.get_text(): …)
cat > "$wt/close-then.py" <<'PYCT'
import ast, sys
tree = ast.Module(body=[n for f in sys.argv[1:] for n in ast.parse(open(f, encoding="utf-8").read()).body], type_ignores=[])
READ = {"get_text", "get_active_id", "get_active", "get_value", "get_active_text", "get_filename"}
calls = [n for n in ast.walk(tree) if isinstance(n, ast.Call) and getattr(n.func, "id", "") == "close_then"]
bad = [n.lineno for n in calls for a in n.args if isinstance(a, ast.Lambda) for x in ast.walk(a.body)
       if isinstance(x, ast.Attribute) and x.attr in READ]
assert len(calls) >= 5 and not bad, f"{len(calls)} close_then calls, widget read after destroy on line(s) {bad}"
PYCT
check "Control Center → Users → Change…: a widget is read after the dialog is destroyed (Save does nothing, #242)" \
      "python3 -B $wt/close-then.py $CCUI"
# Review 2026-12-18: a name that is read but never set anywhere in its file is a NameError waiting in a branch nobody
# ran – "if saved and secured" in connect_wifi after #228 renamed the variable: a Wi-Fi without a password that did not
# connect left the Setup Wizard on "Connecting …" for good. Every Python tool and the shared module; a syntax check does
# not see it. (Coarse on purpose: set in ANY scope of the file counts, so it never complains about correct code.)
cat > "$wt/names.py" <<'PYNM'
import ast, builtins, sys
bad, seen = [], []
for path in sys.argv[1:]:
    try:
        src = open(path, encoding="utf-8").read()
    except (UnicodeDecodeError, OSError):
        continue
    if not (path.endswith(".py") or src.startswith(("#!/usr/bin/python3", "#!/usr/bin/env python3"))):
        continue
    tree = ast.parse(src, path)
    bound = set(dir(builtins)) | {"__file__", "__name__", "__doc__"}
    for n in ast.walk(tree):
        if isinstance(n, ast.Name) and isinstance(n.ctx, (ast.Store, ast.Del)):
            bound.add(n.id)
        elif isinstance(n, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
            bound.add(n.name)
        elif isinstance(n, ast.arg):
            bound.add(n.arg)
        elif isinstance(n, ast.alias):
            bound.add((n.asname or n.name).split(".")[0])
        elif isinstance(n, ast.ExceptHandler) and n.name:
            bound.add(n.name)
        elif isinstance(n, (ast.Global, ast.Nonlocal)):
            bound.update(n.names)
        elif isinstance(n, (ast.MatchAs, ast.MatchStar)) and n.name:
            bound.add(n.name)
    bad += [f"{path}:{n.lineno} {n.id}" for n in ast.walk(tree)
            if isinstance(n, ast.Name) and isinstance(n.ctx, ast.Load) and n.id not in bound]
    seen.append(path)
assert len(seen) >= 20 and not bad, f"{len(seen)} Python files, never set: {bad}"
PYNM
check "a Python tool reads a name that is never set in its file (NameError in a branch nobody ran)" \
      "python3 -B $wt/names.py /usr/local/bin/* /usr/local/sbin/* /usr/local/lib/simpleos/* /usr/local/lib/simpleos/python/simpleos/*.py"
check "Users: an empty password is accepted" "printf '\\n' | env SIMPLEOS_USERS_TEST=1 SIMPLEOS_USERS_ETC=$ue SIMPLEOS_USERS_CALLER=pax $UH --create bob Bob standard >/dev/null 2>&1; [ \$? -eq 2 ]"
rm -rf "${ue:?}"
check "accountsservice missing (account pictures on the login screen, #68)" "dpkg -s accountsservice >/dev/null 2>&1"
# #43: Simple OS's own texts in German (tools/i18n.py build -> simpleos.mo); English systems keep the English text
MO=/usr/share/locale/de/LC_MESSAGES/simpleos.mo
check "Translations: German catalog missing or not readable" \
      "[ -s $MO ] && python3 -c 'import gettext; t = gettext.translation(\"simpleos\", languages=[\"de\"]); assert t.gettext(\"Software Center\") == \"Software-Center\" and t.gettext(\"Users\") == \"Benutzer\"'"
# #174: "_t Strong" (no quotes) was never collected – the Wi-Fi signal, taskbar setup, "Muted" stayed English
check "Translations: bare words like '_t Strong' stay English (#174)" \
      "python3 -c 'import gettext; t = gettext.translation(\"simpleos\", languages=[\"de\"]); assert t.gettext(\"Strong\") == \"Stark\" and t.gettext(\"Muted\") == \"Stumm\" and t.gettext(\"Bottom\") == \"Unten\"'"
check "Translations: Python tools translate through gettext (wizard, Control Center, Software Center)" \
      "env -i LANGUAGE=de PATH=/usr/bin:/bin python3 -c \"$PYLOAD; c = load('c', '/usr/local/bin/simpleos-control-center'); assert ('users', 'Benutzer', 'system-users') in c.PAGES, c.PAGES\" 2>/dev/null"
check "Translations: an English system shows translated texts" \
      "env -i LANGUAGE=en LANG=en_US.UTF-8 PATH=/usr/bin:/bin python3 -c \"$PYLOAD; c = load('c', '/usr/local/bin/simpleos-control-center'); assert ('users', 'Users', 'system-users') in c.PAGES\" 2>/dev/null"
check "Translations: i18n.sh missing or _t changes English text" \
      "[ \"\$(env -i PATH=/usr/bin:/bin LANG=en_US.UTF-8 sh -c '. /usr/local/lib/simpleos/i18n.sh; _t \"Backups\"')\" = Backups ] && command -v gettext >/dev/null"
# #206: _t calls gettext only when a catalog exists for the wanted language – in English no process per text
tg=$(mktemp -d); printf '#!/bin/sh\necho "$2" >> %s/calls; printf %%s "$2"\n' "$tg" > "$tg/gettext"; chmod 0755 "$tg/gettext"
check "Translations: _t starts gettext in English / not in German (#206)" \
      "env -i PATH=$tg:/usr/bin:/bin LANG=en_US.UTF-8 sh -c '. /usr/local/lib/simpleos/i18n.sh; _t Backups' >/dev/null && [ ! -e $tg/calls ] &&
       env -i PATH=$tg:/usr/bin:/bin LANG=en_US.UTF-8 LANGUAGE=de sh -c '. /usr/local/lib/simpleos/i18n.sh; _t Backups' >/dev/null && grep -qx Backups $tg/calls"
rm -rf "$tg"
check "Translations: a shell tool uses _t without i18n.sh or common.sh" \
      "(for f in \$(grep -l '\\\$(_t ' /usr/local/bin/* /usr/local/sbin/* 2>/dev/null); do head -1 \$f | grep -q python && continue; grep -q 'common.sh\\|i18n.sh' \$f || { echo \$f >&2; exit 1; }; done)"
check "Translations: an own launcher without a German name (Name[de])" \
      "(for f in /usr/share/applications/simpleos-*.desktop; do grep -q '^Name\\[de\\]=' \$f || { echo \$f >&2; exit 1; }; done)"
mlt=$(mktemp -d)
printf '<openbox_menu>\n  <menu id="root-menu" label="Simple OS">\n    <item label="Files"/>\n    <item label="What&apos;s New"/>\n  </menu>\n</openbox_menu>\n' > "$mlt/menu.xml"
check "Translations: the Openbox menu is not translated (menu-lang)" \
      "env -i LANGUAGE=de PATH=/usr/bin:/bin /usr/local/lib/simpleos/menu-lang $mlt/menu.xml && grep -q 'label=\"Dateien\"' $mlt/menu-simpleos.xml &&
       grep -q 'label=\"Neuigkeiten\"' $mlt/menu-simpleos.xml && python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' $mlt/menu-simpleos.xml"
# #209: the sign-in snippet runs menu-lang only when something changed – the menu, a translation or the language
ML83=/etc/X11/Xsession.d/83simpleos-menu-lang
mlh=$(mktemp -d); mkdir -p "$mlh/.config/openbox"; cp "$mlt/menu.xml" "$mlh/.config/openbox/menu.xml"
ml83() { env -i HOME="$mlh" LANGUAGE="$1" PATH=/usr/bin:/bin sh -c ". $ML83"; stat -c %Y.%y "$mlh/.config/openbox/menu-simpleos.xml"; }
check "Sign-in: the Openbox menu is translated again although nothing changed, or not after a change (#209)" \
      "a=\$(ml83 de) && grep -q 'label=\"Dateien\"' $mlh/.config/openbox/menu-simpleos.xml && sleep 0.05 && [ \"\$(ml83 de)\" = \"\$a\" ] &&
       b=\$(ml83 fr) && [ \"\$b\" != \"\$a\" ] && grep -q 'label=\"Fichiers\"' $mlh/.config/openbox/menu-simpleos.xml &&
       sleep 0.05 && touch $mlh/.config/openbox/menu.xml && [ \"\$(ml83 fr)\" != \"\$b\" ]"
# Xsession sources it under set -e: a stamp that cannot be written (here a folder in its place – root writes anywhere
# else) must not end the sign-in (#235)
# #265: a new Simple OS version translates again (the .mo of the update can be older than the menu copy)
printf 'VERSION_ID="9.9.8"\n' > "$mlh/osr"
check "Sign-in: the Openbox menu is not translated again after an update (only the version changed, #265)" \
      "a=\$(ml83 fr) && sleep 0.05 && [ \"\$(env -i HOME=$mlh LANGUAGE=fr PATH=/usr/bin:/bin SIMPLEOS_OS_RELEASE=$mlh/osr sh -c '. $ML83'; stat -c %Y.%y $mlh/.config/openbox/menu-simpleos.xml)\" != \"\$a\" ] &&
       grep -q '|\"9.9.8\"\$' $mlh/.config/openbox/.menu-simpleos.lang"
rm -f "$mlh/.config/openbox/.menu-simpleos.lang"; mkdir "$mlh/.config/openbox/.menu-simpleos.lang"
check "Sign-in: a failed write of the menu stamp ends Xsession (set -e, #235)" \
      "[ \"\$(env -i HOME=$mlh LANGUAGE=de PATH=/usr/bin:/bin sh -ec '. $ML83; echo survived' 2>/dev/null)\" = survived ]"
rm -rf "${mlh:?}"
mlf=$(mktemp -d); cp "$mlt/menu.xml" "$mlf/"; mkdir "$mlf/menu-simpleos.xml"
check "Translations: menu-lang reports success although it could not write the menu (#274: the sign-in then never tries again)" \
      "! env -i LANGUAGE=de PATH=/usr/bin:/bin /usr/local/lib/simpleos/menu-lang $mlf/menu.xml 2>/dev/null"
rm -rf "${mlf:?}" "${mlt:?}"
# A power cut leaves files that are younger than half a minute empty (stress test for 2.0): with an empty rc.xml, menu or
# autostart Openbox shows an error and no desktop, at every sign-in from then on; an empty tint2rc gives a taskbar without
# start button and clock. The sign-in brings such files back before Openbox reads them, and leaves everything else alone
CR79=/etc/X11/Xsession.d/79simpleos-config-rescue
crh=$(mktemp -d); crc=$crh/.config
cr_new() { rm -rf "$crc"; mkdir -p "$crc/simpleos"; cp -r /etc/skel/.config/openbox /etc/skel/.config/tint2 "$crc/"; cp "$crc/openbox/menu.xml" "$crc/openbox/menu-simpleos.xml"; }
cr_run() { env -i HOME="$crh" PATH=/usr/local/bin:/usr/bin:/bin "$@" sh -ec ". $CR79; echo survived" 2>/dev/null; }
cr_new; for f in openbox/rc.xml openbox/menu.xml openbox/autostart openbox/menu-simpleos.xml tint2/tint2rc; do : > "$crc/$f"; done
check "Sign-in: empty settings files of the desktop stay empty (no taskbar, no menu after a power cut)" \
      "[ \"\$(cr_run)\" = survived ] && (for f in openbox/rc.xml openbox/menu.xml openbox/autostart tint2/tint2rc; do cmp $crc/\$f /etc/skel/.config/\$f || exit 1; done) &&
       [ ! -e $crc/openbox/menu-simpleos.xml ]"
cr_new; head -c 4000 /dev/urandom > "$crc/tint2/tint2rc"; head -c 6000 /etc/skel/.config/openbox/rc.xml > "$crc/openbox/rc.xml"; cp "$crc/openbox/rc.xml" "$crh/half"
check "Sign-in: half-written or unreadable settings files of the desktop are not replaced, or the old one is not kept" \
      "[ \"\$(cr_run)\" = survived ] && cmp $crc/openbox/rc.xml /etc/skel/.config/openbox/rc.xml && cmp $crc/tint2/tint2rc /etc/skel/.config/tint2/tint2rc &&
       cmp $crc/openbox/rc.xml.broken $crh/half && [ -s $crc/tint2/tint2rc.broken ]"
cr_new; printf '# mine\nxterm &\n' > "$crc/openbox/autostart"; sed -i 's/<number>4</<number>7</' "$crc/openbox/rc.xml"; printf 'panel_items = T\n# äöü\n' > "$crc/tint2/tint2rc"; rm "$crc/openbox/menu.xml"
check "Sign-in: the settings rescue touches files of the account that are fine, or brings back a deleted one" \
      "a=\$(cd $crc && find . -type f -exec stat -c '%n %Y %i %s' {} + | sort) && [ \"\$(cr_run)\" = survived ] &&
       [ \"\$(cd $crc && find . -type f -exec stat -c '%n %Y %i %s' {} + | sort)\" = \"\$a\" ]"
cr_new; mkdir -p "$crc/dunst" "$crc/rofi" "$crc/autostart"; : > "$crc/dunst/dunstrc"; mkdir "$crc/gtk-3.0"; head -c 4000 /dev/urandom > "$crc/gtk-3.0/settings.ini"; : > "$crc/autostart/blueman.desktop"; printf '/* mine */\n' > "$crc/rofi/config.rasi"
check "Sign-in: another empty or unreadable settings file from Simple OS stays that way, or an emptied autostart entry (switched off) comes back" \
      "[ \"\$(cr_run)\" = survived ] && cmp $crc/dunst/dunstrc /etc/skel/.config/dunst/dunstrc && cmp $crc/gtk-3.0/settings.ini /etc/skel/.config/gtk-3.0/settings.ini && [ ! -s $crc/autostart/blueman.desktop ] &&
       grep -q mine $crc/rofi/config.rasi && [ ! -e $crc/picom/picom.conf ]"
cr_new; : > "$crc/tint2/tint2rc"; printf 'mode=dark\naccent=blue\n' > "$crc/simpleos/theme"
check "Sign-in: a taskbar that was brought back loses the account's accent color" \
      "[ \"\$(cr_run)\" = survived ] && grep -qi '#89b4fa' $crc/tint2/tint2rc && grep -qx 'accent=blue' $crc/simpleos/theme"
# … the search, the apps' look and the running settings have it too, and the light mode: each file alone can be the empty one
cr_look() { cr_new; for d in rofi gtk-3.0 gtk-4.0 xsettingsd; do cp -r "/etc/skel/.config/$d" "$crc/"; done
    env -i HOME="$crh" PATH=/usr/local/bin:/usr/bin:/bin simpleos-theme --mode light --accent green --no-wallpaper >/dev/null 2>&1; : > "$crc/$1"; }
check "Sign-in: a settings file that was brought back makes an account with light mode and an accent partly dark and blue" \
      "(for f in rofi/config.rasi gtk-3.0/settings.ini gtk-4.0/settings.ini xsettingsd/xsettingsd.conf; do
           cr_look \$f; [ \"\$(cr_run)\" = survived ] && grep -qE '^ *accent: *#40a02b;' $crc/rofi/config.rasi && grep -qE '^ *bg: *#eff1f5;' $crc/rofi/config.rasi &&
               grep -qx 'gtk-theme-name=Arc-Lighter' $crc/gtk-3.0/settings.ini && grep -qx 'gtk-theme-name=Arc-Lighter' $crc/gtk-4.0/settings.ini &&
               grep -qx 'Net/ThemeName \"Arc-Lighter\"' $crc/xsettingsd/xsettingsd.conf && grep -qi '#a6e3a1' $crc/tint2/tint2rc &&
               [ \"\$(cat $crc/simpleos/theme)\" = \"\$(printf 'mode=light\naccent=green')\" ] || exit 1; done)"
# #290: the accent in the apps is in files of its own – with empty images a ticked box and a switch that is on had no picture
cra=$crh/.local/share/simpleos/gtk-accent
check "Sign-in: images or rules of the accent color that a power cut left empty stay empty (#290: switches that are on cannot be seen)" \
      "cr_look simpleos/none && [ -s $cra/green-light/switch-active.png ] && for f in $cra/green-light/*.png; do : > \"\$f\"; done && [ \"\$(cr_run)\" = survived ] &&
       [ -s $cra/green-light/switch-active.png ] && [ -z \"\$(find $cra -type f -size 0)\" ] && : > $crc/gtk-3.0/gtk.css && [ \"\$(cr_run)\" = survived ] &&
       grep -q 'gtk-accent/green-light/switch-active.png' $crc/gtk-3.0/gtk.css"
cr_new; mkdir -p "$crc/gtk-3.0" "$crh/m"; : > "$crc/gtk-3.0/gtk.css"; printf 'mode=dark\naccent=blue\n' > "$crc/simpleos/theme"; rm -rf "$crh/.local"
printf '#!/bin/sh\n: > "$HOME/called"\n' > "$crh/m/simpleos-theme"; chmod +x "$crh/m/simpleos-theme"
check "Sign-in: your own empty gtk.css (standard color) means the colors are written again at every sign-in" \
      "[ \"\$(cr_run PATH=$crh/m:/usr/local/bin:/usr/bin:/bin)\" = survived ] && [ ! -e $crh/called ]"
# user-dirs.dirs from /etc/skel has the English names. On a German system the folders are called Schreibtisch, Dokumente … since
# the first sign-in (home-folders, #157): the desktop was empty, and downloads and screenshots went to other folders
cr_dirs() { cr_new; rm -rf "$crh"/[A-Z]*; mkdir -p "$crc/gtk-3.0"; for d; do mkdir -p "$crh/$d"; done; : > "$crc/user-dirs.dirs"; : > "$crc/gtk-3.0/bookmarks"; }
cr_dir() { env -i HOME="$crh" PATH=/usr/bin:/bin xdg-user-dir "$1"; }
check "Sign-in: an empty user-dirs.dirs comes back with English names although the folders are German (empty desktop)" \
      "cr_dirs Schreibtisch Dokumente Downloads Musik Bilder Videos Vorlagen && echo de_DE > $crc/user-dirs.locale && [ \"\$(cr_run)\" = survived ] &&
       [ \"\$(cr_dir DESKTOP)\" = $crh/Schreibtisch ] && [ \"\$(cr_dir DOCUMENTS)\" = $crh/Dokumente ] && [ \"\$(cr_dir PICTURES)\" = $crh/Bilder ] && [ \"\$(cr_dir DOWNLOAD)\" = $crh/Downloads ]"
check "Sign-in: … the sidebar of the file manager, emptied by the same power cut, stays empty" \
      "grep -qx 'file://$crh/Dokumente Dokumente' $crc/gtk-3.0/bookmarks"
check "Sign-in: an empty user-dirs.dirs and user-dirs.locale: the system's language not used, or a folder that kept its English name lost" \
      "cr_dirs Bureau Documents Téléchargements Musique Pictures && : > $crc/user-dirs.locale && [ \"\$(cr_run LANG=fr_FR.UTF-8)\" = survived ] &&
       [ \"\$(cr_dir DESKTOP)\" = $crh/Bureau ] && [ \"\$(cr_dir DOWNLOAD)\" = $crh/Téléchargements ] && [ \"\$(cr_dir PICTURES)\" = $crh/Pictures ] && grep -qx fr_FR $crc/user-dirs.locale"
check "Sign-in: an empty user-dirs.dirs, and user-dirs.locale still from /etc/skel: English names for German folders" \
      "cr_dirs Schreibtisch Dokumente && echo en_US > $crc/user-dirs.locale && [ \"\$(cr_run LANG=de_DE.UTF-8)\" = survived ] &&
       [ \"\$(cr_dir DESKTOP)\" = $crh/Schreibtisch ] && [ \"\$(cr_dir DOCUMENTS)\" = $crh/Dokumente ] && grep -qx de_DE $crc/user-dirs.locale"
check "Sign-in: an empty user-dirs.dirs of an English account does not come back, or own bookmarks are lost with it" \
      "cr_dirs Desktop Documents Downloads && echo en_US > $crc/user-dirs.locale && echo 'file:///mnt Mine' > $crc/gtk-3.0/bookmarks && [ \"\$(cr_run LANG=de_DE.UTF-8)\" = survived ] &&
       cmp $crc/user-dirs.dirs /etc/skel/.config/user-dirs.dirs && [ \"\$(cat $crc/gtk-3.0/bookmarks)\" = 'file:///mnt Mine' ]"
rm -rf "${crh:?}"
for home in /etc/skel /home/simple; do
    check "Translations: rc.xml does not load the translated menu first in $home" \
          "awk '/<file>menu-simpleos.xml<\\/file>/{a=NR} /<file>menu.xml<\\/file>/{b=NR} END{exit !(a && b && a < b)}' '$home/.config/openbox/rc.xml'"
done
check "Translations: German welcome/Windows help pages missing or not chosen" \
      "[ -s /usr/share/simpleos/welcome.de.html ] && [ -s /usr/share/simpleos/windows-programs.de.html ] &&
       grep -q '<html lang=\"de\">' /usr/share/simpleos/welcome.de.html &&
       env -i HOME=$HOME PATH=/usr/bin:/bin LANG=de_DE.UTF-8 python3 /usr/local/lib/simpleos/welcome-viewer --probe 2>/dev/null | grep -qx 'page: /usr/share/simpleos/welcome.de.html' &&
       env -i HOME=$HOME PATH=/usr/bin:/bin LANG=de_DE.UTF-8 python3 /usr/local/lib/simpleos/welcome-viewer --probe windows-programs.html 2>/dev/null | grep -qx 'page: /usr/share/simpleos/windows-programs.de.html'"
# #217: one rule for "the translated file next to it" – the welcome pages (welcome.de.html) and What's New (whats-new.de)
loc=$(mktemp -d); touch "$loc/page.html" "$loc/page.de.html" "$loc/notes" "$loc/notes.fr"
locpick() { env -i PATH=/usr/bin:/bin "$@" python3 -B -c "import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python')
from pathlib import Path; from simpleos.i18n import localized
p = localized('$loc/page.html'); n = localized(Path('$loc/notes')); assert isinstance(n, Path)
print(p.rsplit('/', 1)[1], n.name)"; }
check "Translations: the translated page or What's New not picked, or picked in English (#217)" \
      "[ \"\$(locpick LANGUAGE=de)\" = 'page.de.html notes' ] && [ \"\$(locpick LANG=fr_FR.UTF-8)\" = 'page.html notes.fr' ] &&
       [ \"\$(locpick LANGUAGE=fr_CH:de LANG=de_DE.UTF-8)\" = 'page.de.html notes.fr' ] && [ \"\$(locpick LANGUAGE=en:de)\" = 'page.html notes' ] &&
       [ \"\$(locpick LANG=C.UTF-8)\" = 'page.html notes' ] && [ \"\$(locpick)\" = 'page.html notes' ] &&
       [ \"\$(env -i PATH=/usr/bin:/bin LANG=fr_FR.UTF-8 python3 -B -c \"$PYLOAD; print(load('wn', '/usr/local/bin/simpleos-whats-new').NOTES)\")\" = /usr/share/simpleos/whats-new.fr ]"
rm -rf "$loc"
check "Translations: polkit asks in English only" "[ \$(grep -l 'message xml:lang=\"de\"' /usr/share/polkit-1/actions/org.simpleos.*.policy | wc -l) -eq \$(ls /usr/share/polkit-1/actions/org.simpleos.*.policy | wc -l) ]"
# (Rofi's "Search" placeholder: the wrapper check below; the shortcut overview in French: part 20)
# #216: the wrapper reads the placeholder and the scale without tr/sed/head – the same arguments as before
rw=$(mktemp -d); printf '#!/bin/sh\nprintf "%%s\\n" "$@"\n' > "$rw/real"; chmod 0755 "$rw/real"
printf 'x=1\npercent=abc\npercent=150\npercent=200\n' > "$rw/scale"
printf '#!/bin/sh\nprintf "%%s" '"'"'Su"ch\\e'"'"'\n' > "$rw/gettext"; chmod 0755 "$rw/gettext"   # a translation with " and \\
check "Rofi wrapper: German placeholder or the scale from the cache wrong (#216)" \
      "out=\$(env -i HOME=$rw LANG=en_US.UTF-8 LANGUAGE=de PATH=$rw:/usr/bin:/bin SIMPLEOS_ROFI=$rw/real SIMPLEOS_SCALE_CACHE=$rw/scale /usr/local/bin/rofi -dmenu) &&
       printf '%s\n' \"\$out\" | grep -qx 'entry { placeholder: \"Suche\"; }' && printf '%s\n' \"\$out\" | grep -qx -- '-dpi' &&
       printf '%s\n' \"\$out\" | grep -qx 144"
rm -rf "${rw:?}"
# French (1.2): the same pieces as German – catalog, launchers, polkit, menu, the three pages, Thunar's right-click actions
check "Translations: French catalog missing or not readable" \
      "[ -s /usr/share/locale/fr/LC_MESSAGES/simpleos.mo ] && python3 -c 'import gettext; t = gettext.translation(\"simpleos\", languages=[\"fr\"]); assert t.gettext(\"Users\") == \"Utilisateurs\" and t.gettext(\"Done\") == \"Terminé\"'"
check "Translations: an own launcher without a French name (Name[fr])" \
      "(for f in /usr/share/applications/simpleos-*.desktop; do grep -q '^Name\\[fr\\]=' \$f || { echo \$f >&2; exit 1; }; done)"
check "Translations: polkit asks in French nowhere" "[ \$(grep -l 'message xml:lang=\"fr\"' /usr/share/polkit-1/actions/org.simpleos.*.policy | wc -l) -eq \$(ls /usr/share/polkit-1/actions/org.simpleos.*.policy | wc -l) ]"
check "Translations: French welcome/Windows help pages or What's new missing" \
      "[ -s /usr/share/simpleos/welcome.fr.html ] && [ -s /usr/share/simpleos/windows-programs.fr.html ] && [ -s /usr/share/simpleos/whats-new.fr ] &&
       grep -q '<html lang=\"fr\">' /usr/share/simpleos/welcome.fr.html && [ \$(grep -c 'xml:lang=\"fr\"' /etc/skel/.config/Thunar/uca.xml) -eq \$(grep -c 'xml:lang=\"de\"' /etc/skel/.config/Thunar/uca.xml) ]"
mlt=$(mktemp -d)
printf '<openbox_menu>\n  <menu id="root-menu" label="Simple OS">\n    <item label="Files"/>\n  </menu>\n</openbox_menu>\n' > "$mlt/menu.xml"
check "Translations: the Openbox menu is not translated into French (menu-lang)" \
      "env -i LANGUAGE=fr PATH=/usr/bin:/bin /usr/local/lib/simpleos/menu-lang $mlt/menu.xml && grep -q 'label=\"Fichiers\"' $mlt/menu-simpleos.xml"
rm -rf "${mlt:?}"
# #48: AppArmor loads the profiles of the installed packages at boot (the kernel module alone loaded none)
check "AppArmor: package missing or its boot service not enabled" \
      "dpkg -s apparmor >/dev/null 2>&1 && [ -x /sbin/apparmor_parser ] && systemctl is-enabled apparmor.service >/dev/null 2>&1"
check "AppArmor: a profile in /etc/apparmor.d does not compile (it would not load at boot)" \
      "(for f in /etc/apparmor.d/*; do [ -f \"\$f\" ] || continue; /sbin/apparmor_parser -Q -K \"\$f\" >/dev/null 2>&1 || { echo \"\$f\" >&2; exit 1; }; done)"
check "AppArmor: extra profile sets installed (untested confinement)" "! dpkg -s apparmor-profiles >/dev/null 2>&1 && ! dpkg -s apparmor-profiles-extra >/dev/null 2>&1"
POL=/usr/share/polkit-1/actions/org.simpleos.power-tools.policy
check "Polkit: power tools invalid" "python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' $POL 2>/dev/null"
check "Polkit: actions wrong (governor still there / backup, cleaner without a password)" \
      "python3 -c 'import sys, xml.etree.ElementTree as E
r = E.parse(sys.argv[1]).getroot(); a = {x.get(\"id\"): x for x in r.findall(\"action\")}
assert \"org.simpleos.governor\" not in a, sorted(a)
for k, p in ((\"org.simpleos.backup\", \"/usr/local/sbin/simpleos-backup-helper\"), (\"org.simpleos.cleaner\", \"/usr/local/sbin/simpleos-cleaner-helper\")):
    assert a[k].find(\"annotate\").text == p, k
    assert a[k].find(\"defaults\").findtext(\"allow_active\") == \"auth_admin_keep\", k' $POL"
