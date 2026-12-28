new_sandbox; helper_mocks   # this part's own $wt and dummies (01-sandbox.sh, #222)
DWC=$wt/home/.config/simpleos/wallpaper-schedule
wallpaper_mocks
# ---- Light/dark live (simpleos-theme): a) GTK settings.ini + gsettings + XSETTINGS (xsettingsd SIGHUP),
#      b) openbox --reconfigure, c) wallpaper via simpleos-wallpaper (pcmanfm --set-wallpaper), d) Rofi colors + tint2
TH=/usr/local/bin/simpleos-theme
th=$wt/theme-home
for t in dirname setsid; do [ -e "$wt/sys/$t" ] || ln -s "$(command -v $t)" "$wt/sys/$t"; done
printf '#!/bin/sh\necho "gsettings $*" >> "$WT/gsettings"\n' > "$wt/mock/gsettings"
printf '#!/bin/sh\necho "pkill $*" >> "$WT/pkill"\ncase "$*" in *xsettingsd*) [ "${XSD_RUNNING:-0}" = 1 ] ;; *) exit 0 ;; esac\n' > "$wt/mock/pkill"
printf '#!/bin/sh\necho "xsettingsd $*" >> "$WT/xsd"\n' > "$wt/mock/xsettingsd"
# sets the entry in the pcmanfm configuration like the original
printf '#!/bin/sh\necho "$*" >> "$WT/wallpaper"\nsed -i "s|^wallpaper=.*|wallpaper=$1|" "$HOME/.config/pcmanfm/default/desktop-items-0.conf"\n' > "$wt/mock/simpleos-wallpaper"
printf '#!/bin/sh\necho "${SCHEDULE:-off}"\necho day\n' > "$wt/mock/simpleos-wallpaper-schedule"
printf '#!/bin/sh\necho "taskbar $* DISPLAY=$DISPLAY" >> "$WT/taskbar"\n' > "$wt/mock/simpleos-taskbar-select"
chmod 0755 "$wt/mock/gsettings" "$wt/mock/pkill" "$wt/mock/xsettingsd" "$wt/mock/simpleos-wallpaper" \
           "$wt/mock/simpleos-wallpaper-schedule" "$wt/mock/simpleos-taskbar-select"
# fresh home: configuration from skel, taskbar "Match theme", wallpaper $1 (empty = Simple OS night)
theme_home() {
    rm -rf "$th"; mkdir -p "$th/.config/simpleos" "$th/.config/pcmanfm/default"
    for d in gtk-3.0 gtk-4.0 rofi tint2 xsettingsd; do cp -r "/etc/skel/.config/$d" "$th/.config/"; done
    cp /etc/skel/.gtkrc-2.0 "$th/"
    echo "style=theme" > "$th/.config/simpleos/taskbar"
    printf '[*]\nwallpaper=%s\n' "${1:-/usr/share/backgrounds/simpleos/wallpaper.png}" > "$th/.config/pcmanfm/default/desktop-items-0.conf"
}
# tcase description "variables" "arguments" "condition" – simpleos-theme with home $th
tcase() {
    rm -rf "${wt:?}/run" "${S:?}"; mkdir -p "$wt/run" "$S"
    for m in "$wt/mock/"*; do ln -s "$m" "$wt/run/"; done
    rc=0
    # shellcheck disable=SC2086
    $ENV -i HOME="$th" WT="$S" PATH="$wt/run:$wt/sys" $2 "$wt/sys/sh" $TH $3 >"$S/out" 2>&1 || rc=$?
    check "simpleos-theme [$1]: exit code $rc instead of 0" "[ $rc -eq 0 ]"
    check "simpleos-theme [$1]" "$4"
}
G3=$th/.config/gtk-3.0/settings.ini RASI=$th/.config/rofi/config.rasi XSD=$th/.config/xsettingsd/xsettingsd.conf
theme_home
tcase "light, running session" "DISPLAY=:0 XSD_RUNNING=1" "--mode light" \
    'grep -qx "gtk-theme-name=Arc-Lighter" '"$G3"' && grep -qx "gtk-application-prefer-dark-theme=0" '"$G3"' &&
     grep -qx "gtk-theme-name=Arc-Lighter" '"$th"'/.config/gtk-4.0/settings.ini && grep -qx "gtk-theme-name=\"Arc-Lighter\"" '"$th"'/.gtkrc-2.0 &&
     grep -qx "gsettings set org.gnome.desktop.interface color-scheme prefer-light" $S/gsettings &&
     grep -qx "gsettings set org.gnome.desktop.interface gtk-theme Arc-Lighter" $S/gsettings &&
     grep -qx "Net/ThemeName \"Arc-Lighter\"" '"$XSD"' && grep -qx "Net/IconThemeName \"Papirus-Light\"" '"$XSD"' && grep -qx "Gtk/FontName \"Inter 10\"" '"$XSD"' &&
     grep -qx "pkill -HUP -u $(id -u) -x xsettingsd" $S/pkill && [ ! -e $S/xsd ] &&
     grep -qx "openbox --reconfigure" $S/power &&
     grep -qx "/usr/share/backgrounds/simpleos/wallpaper-day.png" $S/wallpaper &&
     grep -qE "^ *bg: *#eff1f5;" '"$RASI"' && grep -qE "^ *fg: *#4c4f69;" '"$RASI"' && grep -qE "^ *accent: *#fe640b;" '"$RASI"' &&
     grep -qE "^ *sel: *#fe640b40;" '"$RASI"' &&
     grep -qx "taskbar --apply DISPLAY=" $S/taskbar && grep -qx "pkill -USR1 -u $(id -u) -x tint2" $S/pkill'
tcase "dark again" "DISPLAY=:0 XSD_RUNNING=1" "--mode dark" \
    'grep -qx "gtk-theme-name=Arc-Dark" '"$G3"' && grep -qx "gtk-application-prefer-dark-theme=0" '"$G3"' &&
     grep -qx "gsettings set org.gnome.desktop.interface color-scheme prefer-dark" $S/gsettings &&
     grep -qx "Net/ThemeName \"Arc-Dark\"" '"$XSD"' && grep -qx "pkill -HUP -u $(id -u) -x xsettingsd" $S/pkill &&
     grep -qx "openbox --reconfigure" $S/power && grep -qx "/usr/share/backgrounds/simpleos/wallpaper.png" $S/wallpaper &&
     grep -qE "^ *bg: *#1e1e2e;" '"$RASI"' && grep -qE "^ *fg: *#cdd6f4;" '"$RASI"' && grep -qE "^ *accent: *#fab387;" '"$RASI"' &&
     cmp -s /etc/skel/.config/rofi/config.rasi '"$RASI"
tcase "xsettingsd not running -> gets started" "DISPLAY=:0" "--mode light" 'waitfor $S/xsd && grep -q "^xsettingsd -c '"$XSD"'" $S/xsd'
theme_home "$wt/files/note.txt"
tcase "own wallpaper stays" "DISPLAY=:0 XSD_RUNNING=1" "--mode light" '[ ! -e $S/wallpaper ]'
theme_home
tcase "Dynamic Wallpaper on -> the background stays with the schedule" "DISPLAY=:0 XSD_RUNNING=1 SCHEDULE=on" "--mode light" '[ ! -e $S/wallpaper ]'
tcase "--no-wallpaper" "DISPLAY=:0 XSD_RUNNING=1" "--mode dark --no-wallpaper" '[ ! -e $S/wallpaper ] && grep -qx "gtk-theme-name=Arc-Dark" '"$G3"
theme_home
tcase "without a screen: files only, no signals" "" "--mode light" \
    'grep -qx "gtk-theme-name=Arc-Lighter" '"$G3"' && [ ! -e $S/power ] && ! grep -q "HUP\|USR1" $S/pkill 2>/dev/null && [ ! -e $S/xsd ]'
# #207: one list of accents (/usr/share/simpleos/palette) – the values exactly as the five copies had them
check "Accent colors: the palette lost or changed a color, or a tool does not read it (#207)" \
      "env SIMPLEOS_WIZARD_DRYRUN=1 python3 -c \"$WZ
import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python'); from simpleos import palette
want = {'blue': ('#89b4fa', '#1e66f5'), 'mauve': ('#cba6f7', '#8839ef'), 'pink': ('#f5c2e7', '#ea76cb'),
        'green': ('#a6e3a1', '#40a02b'), 'peach': ('#fab387', '#fe640b'), 'teal': ('#94e2d5', '#179299')}
assert palette.read() == want and list(palette.ACCENTS) == list(want), palette.ACCENTS
assert w.ACCENTS == [(k, v[0]) for k, v in want.items()] and w.LATTE_ACCENTS == {k: v[1] for k, v in want.items()}
pg = load('pg', '/usr/local/bin/simpleos-progress'); assert pg.ACCENTS == want
c = load('c', '/usr/local/bin/simpleos-control-center'); assert c.ACCENTS == list(want)
assert palette.read('/nonexistent') == {'peach': ('#fab387', '#fe640b')}\" &&
       ! env -i PATH=/usr/bin:/bin HOME=/nonexistent /usr/local/bin/simpleos-theme --accent purple --no-wallpaper >/dev/null 2>&1"
# #207: one reader of the theme state – what simpleos-theme writes (and sources), defaults for what is missing/unknown
ts=$(mktemp -d); mkdir -p "$ts/.config/simpleos"
check "Theme state: read differently by Control Center, Setup Wizard and progress window, or wrong (#207)" \
      "printf 'mode=\"light\"\naccent=teal\n' > $ts/.config/simpleos/theme && env HOME=$ts SIMPLEOS_WIZARD_DRYRUN=1 python3 -c \"$WZ
c = load('c', '/usr/local/bin/simpleos-control-center'); pg = load('pg', '/usr/local/bin/simpleos-progress')
from simpleos import palette
assert c.theme_state() == ('light', 'teal') and w.current_theme() == {'mode': 'light', 'accent': 'teal'}, c.theme_state()
assert pg.theme()['accent'] == '#179299' and pg.theme()['bg'] == '#eff1f5'
open('$ts/.config/simpleos/theme', 'w').write('mode=dim\naccent=purple\n')
assert c.theme_state() == ('dark', 'peach') and w.current_theme() == {'mode': 'dark', 'accent': 'peach'}
assert palette.theme_state('/nonexistent') == {'mode': 'dark', 'accent': 'peach'}
open('$ts/.config/simpleos/theme', 'wb').write(b'mode=light\n\xff\n')
assert palette.theme_state() == {'mode': 'dark', 'accent': 'peach'}\" &&
       printf 'mode=light\naccent=pink\n' > $ts/.config/simpleos/theme &&
       [ \"\$(env -i HOME=$ts PATH=/usr/bin:/bin /usr/local/bin/simpleos-theme --show)\" = \"\$(printf 'mode=light\naccent=pink')\" ]"
rm -rf "$ts"
tcase "accent pink in light mode: Latte shade in Rofi" "DISPLAY=:0 XSD_RUNNING=1" "--accent pink" 'grep -qE "^ *accent: *#ea76cb;" '"$RASI"' && grep -qE "^ *sel: *#ea76cb40;" '"$RASI"
# 1.1.2: a config.rasi from before (no "sel" line) gets it after the accent
sed -i '/^ *sel: *#/d' "$RASI"
tcase "accent peach in dark mode, old config.rasi: sel added" "DISPLAY=:0 XSD_RUNNING=1" "--mode dark --accent peach --no-wallpaper" \
    '[ $(grep -cE "^ *sel: *#fab38759;" '"$RASI"') -eq 1 ] && grep -A1 -E "^ *accent: *#fab387;" '"$RASI"' | grep -qE "^ *sel: *#fab38759;"'
# The accent must not recolor the live badge "Install Simple OS" (background 8 uses #cba6f7/#f5c2e7 = mauve/pink)
TRC=$th/.config/tint2/tint2rc
theme_home
tcase "accent mauve: active task + app button, badge unchanged" "DISPLAY=:0" "--accent mauve" \
    'grep -qx "background_color = #cba6f7 25" '"$TRC"' && grep -qx "border_color_pressed = #cba6f7 100" '"$TRC"' &&
     grep -qx "button_font_color = #cba6f7 100" '"$TRC"' && grep -qx "background_color = #cba6f7 100" '"$TRC"' &&
     grep -qx "background_color_pressed = #f5c2e7 100" '"$TRC"
tcase "accent green after mauve: badge still mauve/pink" "DISPLAY=:0" "--accent green" \
    'grep -qx "background_color = #a6e3a1 25" '"$TRC"' && grep -qx "button_font_color = #a6e3a1 100" '"$TRC"' &&
     grep -qx "background_color = #cba6f7 100" '"$TRC"' && grep -qx "border_color_pressed = #f5c2e7 0" '"$TRC"
# #158: radio buttons, switches, progress bars, the selected row stayed Arc's blue whatever the accent
GA=/usr/local/lib/simpleos/gtk-accent
gah=$(mktemp -d)
mkdir -p "$gah/.config/gtk-3.0" && printf '/* mine */\nlabel { font-weight: bold; }\n' > "$gah/.config/gtk-3.0/gtk.css"
check "gtk-accent: green accent not in GTK apps / own gtk.css lines lost (#158)" \
      "env -i HOME=$gah PATH=/usr/bin:/bin $GA --accent green --mode light && c=$gah/.config/gtk-3.0/gtk.css &&
       grep -q '^/\* simpleos-accent begin' \$c && grep -q 'label { font-weight: bold; }' \$c && ! grep -qi '#5294e2' \$c &&
       grep -q '^progressbar progress' \$c && grep -q 'radio:checked.*gtk-accent/green-light/radio-checked.png' \$c &&
       [ -s $gah/.local/share/simpleos/gtk-accent/green-light/switch-active.png ]"
check "gtk-accent: switching to dark writes two blocks / deletes the light images open apps still use (#158, #169)" \
      "env -i HOME=$gah PATH=/usr/bin:/bin $GA --accent green --mode dark && c=$gah/.config/gtk-3.0/gtk.css &&
       [ \$(grep -c 'simpleos-accent begin' \$c) = 1 ] && grep -q 'gtk-accent/green-dark/' \$c && [ -s $gah/.local/share/simpleos/gtk-accent/green-light/switch-active.png ]"
# #202: a folder made before for the same Arc files is used again (the wizard asks on every click) – the same rules,
# no image written again; a missing image makes it again
check "gtk-accent: every image recolored again for a choice made before / a reused folder gives other rules (#202)" \
      "d=$gah/.local/share/simpleos/gtk-accent/green-dark && rm -f \$d/.made && ga() { env -i HOME=$gah PATH=/usr/bin:/bin $GA --accent green --mode dark --show; } &&
       a=\$(ga) && img=\$d/\$(sed -n 2p \$d/.made) && [ -s \"\$img\" ] && m=\$(stat -c %y \"\$img\") && b=\$(ga) && [ \"\$a\" = \"\$b\" ] &&
       [ \"\$m\" = \"\$(stat -c %y \"\$img\")\" ] && rm \"\$img\" && c=\$(ga) && [ \"\$c\" = \"\$a\" ] && [ -s \"\$img\" ]"
# #195: @keyframes steps ("to { … }", "100% { … }") were written as top-level rules – GTK printed a parse error per app
check "gtk-accent: the written block does not parse in GTK / animation steps as top-level rules (#195)" \
      "c=$gah/.config/gtk-3.0/gtk.css && ! grep -qE '^[[:space:]]*(to|from|[0-9.]+%)[[:space:]]*\\{' \$c &&
       python3 -c \"import sys, gi; gi.require_version('Gtk', '3.0'); from gi.repository import Gtk
p = Gtk.CssProvider(); e = []; p.connect('parsing-error', lambda *a: e.append(a[2].message))
p.load_from_data(open(sys.argv[1], 'rb').read()); assert not e, e\" \$c 2>/dev/null"
check "gtk-accent: images of older choices are kept forever (#169)" \
      "env -i HOME=$gah PATH=/usr/bin:/bin $GA --accent teal --mode dark && d=$gah/.local/share/simpleos/gtk-accent &&
       [ -d \$d/teal-dark ] && [ -d \$d/green-dark ] && [ ! -e \$d/green-light ]"
check "gtk-accent: blue (Arc's own) still writes a block / removes your own lines (#158)" \
      "env -i HOME=$gah PATH=/usr/bin:/bin $GA --accent blue --mode dark && c=$gah/.config/gtk-3.0/gtk.css &&
       ! grep -q simpleos-accent \$c && grep -q 'label { font-weight: bold; }' \$c"
# 2.0: peach is the default, but Arc's own color is blue. A new account that skips the Setup Wizard, and the live session, had
# peach menus and blue switches, check boxes and selected rows. The start of the settings service (autostart) writes the
# rules as long as no design was chosen. Not before the wizard is done: the account's rules win over the ones the wizard
# shows a click with, its preview of another accent stayed peach
gan() { rm -rf "${gah:?}"; mkdir -p "$gah"; cp -a /etc/skel/. "$gah/"; mkdir -p "$gah/.config/simpleos"; [ "$1" != done ] || touch "$gah/.config/simpleos/wizard-done"
    [ -z "$2" ] || printf 'mode=dark\naccent=%s\n' "$2" > "$gah/.config/simpleos/theme"; gax "$3"; }
gax() { env -i HOME="$gah" SIMPLEOS_LIVE="${1:-0}" PATH=/usr/local/bin:/usr/bin:/bin /usr/local/bin/simpleos-theme --xsettings; }
gac=$gah/.config/gtk-3.0/gtk.css
check "simpleos-theme --xsettings: live session – switches and selected rows blue instead of peach" \
      "gan '' '' 1 && grep -q 'gtk-accent/peach-dark/' $gac && [ -s $gah/.config/xsettingsd/xsettingsd.conf ]"
check "simpleos-theme --xsettings: Setup Wizard skipped – switches and selected rows blue instead of peach" \
      "gan done '' && grep -q 'gtk-accent/peach-dark/' $gac"
check "simpleos-theme --xsettings: made again at every sign-in" \
      "m=\$(stat -c '%Y %i' $gac) && gax && [ \"\$(stat -c '%Y %i' $gac)\" = \"\$m\" ]"
check "simpleos-theme --xsettings: accent rules before the Setup Wizard is done – its preview of another accent stays peach" \
      "gan '' '' && [ ! -e $gac ]"
check "simpleos-theme --xsettings: writes accent rules although the account chose its design" \
      "gan done blue && [ ! -e $gac ] && gan done green && [ ! -e $gac ]"
rm -rf "$gah"
# #158: migration 160 runs simpleos-theme once with the account's choice (light, pink) – it gives the accent to GTK
# apps (gtk-accent's block in gtk.css) and the light Arc theme
theme_home; printf 'mode=light\naccent=pink\n' > "$th/.config/simpleos/theme"; rm -rf "${S:?}"; mkdir -p "$S"
$ENV -i HOME="$th" WT="$S" PATH="$wt/mock:$wt/py:$wt/sys" sh /usr/share/simpleos/edition/migrations/user/160-gtk-accent   # $wt/py: python3 for gtk-accent
check "simpleos-theme / migration 160 do not apply the accent to GTK apps (#158)" \
      "grep -q 'simpleos-accent begin' $th/.config/gtk-3.0/gtk.css && grep -q 'gtk-accent/pink-light/' $th/.config/gtk-3.0/gtk.css &&
       grep -qx 'gtk-theme-name=Arc-Lighter' $th/.config/gtk-3.0/settings.ini"
check "Setup Wizard: buttons look clickable while it installs (#196)" \
      "env SIMPLEOS_WIZARD_DRYRUN=1 python3 -c \"$WZ; import re; assert re.search(r'button:disabled *\\{ *opacity', w.CSS)\""
check "Setup Wizard always dark / mode not live (#158)" \
      "env SIMPLEOS_WIZARD_DRYRUN=1 python3 -c \"$WZ; from types import SimpleNamespace as N
props, css = {}, []
w.window.Gtk = N(Settings=N(get_default=lambda: N(set_property=props.__setitem__)))
w.window.threading = N(Thread=lambda target, daemon: N(start=lambda: None))
f = N(mode='dark', accent='blue', css=N(load_from_data=css.append), accent_rules={}, load_accent_rules=lambda *a: None)
f.apply_css = lambda: w.Wizard.apply_css(f)
w.Wizard.on_mode(f, N(get_active=lambda: True), 'light')
assert f.mode == 'light' and css and b'#eff1f5' in css[-1] and props['gtk-theme-name'] == 'Arc-Lighter', props
w.Wizard.on_mode(f, N(get_active=lambda: True), 'dark')
assert b'#1e1e2e' in css[-1] and props['gtk-theme-name'] == 'Arc-Dark' and props['gtk-application-prefer-dark-theme'] is True\" 2>/dev/null"
# #202: the app widgets' accent (gtk-accent, 0.5–1.5 s) once per accent and mode, after a click in the background –
# a result that comes after a newer click is kept for later but not shown
check "Setup Wizard: accent rules of an older click shown / not kept, or still read on every click (#202)" \
      "env SIMPLEOS_WIZARD_DRYRUN=1 python3 -c \"$WZ
class F: pass
f = F(); f.accent_rules = {}; f.accent, f.mode = 'green', 'dark'; shown = []
f.accent_css = type('C', (), {'load_from_data': lambda self, b: shown.append(b)})()
assert w.Wizard.load_accent_rules(f, ('mauve', 'dark'), 'M') is False and shown == [] and f.accent_rules == {('mauve', 'dark'): 'M'}
w.Wizard.load_accent_rules(f, ('green', 'dark'), 'G'); assert shown == [b'G'], shown
assert w.accent_rules('green', 'dark') == '', 'DRYRUN: no gtk-accent'
from types import SimpleNamespace as N
started, loaded = [], []
w.window.Gtk = N(Settings=N(get_default=lambda: N(set_property=lambda *a: None)))
w.window.threading = N(Thread=lambda target, daemon: N(start=lambda: started.append(1)))
g = N(mode='dark', accent='green', css=N(load_from_data=lambda b: None), accent_rules={('green', 'dark'): 'G'},
      load_accent_rules=lambda key, rules: loaded.append(key))
w.Wizard.apply_css(g); assert loaded == [('green', 'dark')] and started == [], (loaded, started)
g.accent = 'mauve'; w.Wizard.apply_css(g); assert started == [1] and loaded == [('green', 'dark')], (loaded, started)\" 2>/dev/null"
check "Setup Wizard: skipped – switches and selected rows stay blue until the next sign-in, or the design comes before the wizard is done" \
      "python3 -c \"$WZ
calls = []
w.window.Gtk = type('G', (), {'main_quit': staticmethod(lambda: calls.append('quit'))})
w.window.run = lambda cmd, wait=True: calls.append((*cmd, wait))
f = type('F', (), {'mark_done': lambda self: calls.append('done')})()
w.Wizard.on_skip(f, None); assert calls == ['done', ('simpleos-theme', '--xsettings', False), 'quit'], calls\" 2>/dev/null"
theme_home
tcase "--xsettings at login" "DISPLAY=:0" "--xsettings" 'grep -qx "Net/ThemeName \"Arc-Dark\"" '"$XSD"' && waitfor $S/xsd && grep -q "^xsettingsd -c " $S/xsd'
check "skel: gtk-application-prefer-dark-theme not 0 (GTK reads the value only at start -> no live switch to light)" \
      "grep -qx 'gtk-application-prefer-dark-theme=0' /etc/skel/.config/gtk-3.0/settings.ini && grep -qx 'gtk-application-prefer-dark-theme=0' /etc/skel/.config/gtk-4.0/settings.ini"
check "skel: XSETTINGS default missing" "grep -qx 'Net/ThemeName \"Arc-Dark\"' /etc/skel/.config/xsettingsd/xsettingsd.conf"
check "Rofi flyouts: fixed text color (unreadable in light mode)" "! grep -q 'text-color: #' /usr/local/lib/simpleos/common.sh"
check "Rofi: built-in dashed border on message/listview" \
      "awk '/^message \\{/,/^\\}/' /etc/skel/.config/rofi/config.rasi | grep -q 'border: *0px;' && awk '/^listview \\{/,/^\\}/' /etc/skel/.config/rofi/config.rasi | grep -q 'border: *0px;'"
for home in /etc/skel /home/simple; do
    check "autostart: XSETTINGS service missing in $home" "grep -qx 'simpleos-theme --xsettings' '$home/.config/openbox/autostart'"
done
# Dynamic Wallpaper also switches light/dark on request (without setting the background a second time)
# Theme dummy: the current mode is kept across the test cases ($wt/fake-mode)
rm -f "$wt/fake-mode"
cat > "$wt/mock/fake-theme" <<MOCK
#!/bin/sh
[ "\$1" = --show ] && { echo "mode=\$(cat "$wt/fake-mode" 2>/dev/null || echo dark)"; exit 0; }
echo "theme \$*" >> "\$WT/themecalls"; [ "\$1" = --mode ] && echo "\$2" > "$wt/fake-mode"
MOCK
chmod 0755 "$wt/mock/fake-theme"
rm -f "$wt/mock/simpleos-wallpaper-schedule"
DWT="SIMPLEOS_NIGHTLIGHT=nlstatus SIMPLEOS_WALLPAPER=setwp SIMPLEOS_THEME=fake-theme"
rm -f "$DWC" "$wt/home/.cache/simpleos-wallpaper-schedule.state"
hcase "$DW --on" "schedule on (noon)" "" "$DWT SIMPLEOS_HOUR=12" "" '[ ! -e $S/themecalls ]'
hcase "$DW --theme on" "switch the theme too: light at noon" "" "$DWT SIMPLEOS_HOUR=12" "" \
    'grep -qx "theme --mode light --no-wallpaper" $S/themecalls && grep -qx "theme=on" '"$DWC"
hcase "$DW --apply" "evening: dark + dark wallpaper" "" "$DWT SIMPLEOS_HOUR=21" "" \
    'grep -qx "theme --mode dark --no-wallpaper" $S/themecalls && grep -qx "'"$NIGHTWP"'" $S/wp'
hcase "$DW --status" "status with theme" "" "$DWT SIMPLEOS_HOUR=21" "" '[ "$(sed -n 3p $S/out)" = "theme=on" ]'
hcase "$DW --theme off" "no longer switch the theme" "" "$DWT SIMPLEOS_HOUR=12" "" '[ ! -e $S/themecalls ] && grep -qx "theme=off" '"$DWC"
check "simpleos-wallpaper-schedule: invalid --theme value accepted" "! $DW --theme maybe >/dev/null 2>&1"
# #215: --daemon (autostart) sets the right wallpaper and ends – the night light's 5-minute loop calls --apply
ENV0=$ENV; ENV="timeout 5 $ENV0"
hcase "$DW --daemon" "sign-in: day wallpaper at noon, then ends (#215)" "" "$DWT SIMPLEOS_HOUR=12" "" 'grep -qx "'"$DAYWP"'" $S/wp'
ENV=$ENV0
check "night light: its loop no longer brings the dynamic wallpaper along (#215: the only 5-minute check left)" \
      "sed -n '/--daemon)/,/done ;;/p' /usr/local/bin/simpleos-nightlight | grep -qx ' *couple'"
rm -f "$DWC" "$wt/mock/fake-theme" "$wt/mock/pkill" "$wt/mock/gsettings" "$wt/mock/xsettingsd" "$wt/mock/simpleos-wallpaper" \
      "$wt/mock/simpleos-taskbar-select"
rm -rf "${th:?}"
for home in /etc/skel /home/simple; do
    check "autostart: Dynamic Wallpaper missing in $home" "grep -qx 'simpleos-wallpaper-schedule --daemon &' '$home/.config/openbox/autostart'"
    menu=$home/.config/openbox/menu.xml
    for cmd in /usr/local/bin/simpleos-backup /usr/local/bin/simpleos-cleaner '/usr/local/bin/simpleos-dnd --toggle' /usr/local/bin/simpleos-search; do
        check "menu.xml: '$cmd' missing in $home" "grep -qF '<command>$cmd</command>' '$menu'"
    done
    check "menu.xml: Tools submenu missing in $home" "grep -q '<menu id=\"simpleos-tools\" label=\"Tools\"' '$menu'"
done
CCP="$PYLOAD; c = load('c', '/usr/local/bin/simpleos-control-center')"
check "Control Center: System page / size display missing" "python3 -c \"$CCP
assert 'system' in [k for k, _t, _i in c.PAGES]
assert c.human(910166334) == '910.2 MB' and c.human(512) == '512 B'
u, t = c.disk_usage('/'); assert 0 < u <= t, (u, t)\""
for id in simpleos-backup simpleos-cleaner simpleos-dnd; do
    check "launcher $id.desktop missing" "grep -q '^Exec=/usr/local/bin/$id' /usr/share/applications/$id.desktop"
done
help_rows en_US.UTF-8 "$wt/help"
for k in "Super+Left / Super+Right" "Super+Up / Super+Down" "Super+Alt+Arrows" "Super (tap) / Super+Space"; do
    check "keyboard shortcut overview: '$k' missing" "grep -qF '$k' $wt/help"
done
for hl in de_DE fr_FR; do help_rows $hl.UTF-8 "$wt/help-$hl"; done
check "keyboard shortcut overview: unescaped & (markup)" "! cat $wt/help $wt/help-de_DE $wt/help-fr_FR | grep -q '&[^a-z#]' && [ -s $wt/help-fr_FR ]"
check "Launcher: original Timeshift not hidden (duplicates Backups)" \
      "[ ! -f /usr/share/applications/timeshift-gtk.desktop ] || grep -qx 'NoDisplay=true' /usr/local/share/applications/timeshift-gtk.desktop"

# Wallpaper: 2560x1440 PNG (size from the IHDR header), without a logo watermark in the generator
WP=/usr/share/backgrounds/simpleos/wallpaper.png
check "wallpaper not 2560x1440" "python3 -c 'import struct,sys; d=open(sys.argv[1],\"rb\").read(24); assert d[:8]==b\"\\x89PNG\\r\\n\\x1a\\n\" and struct.unpack(\">II\", d[16:24])==(2560,1440)' $WP 2>/dev/null"
# Microcopy: short, natural terms instead of instruction sentences
for f in /usr/local/bin/simpleos-wifi /usr/local/bin/simpleos-powermenu /usr/local/bin/simpleos-update; do
    check "$f: robotic wording" "! grep -qiE 'click a network|click here|click to (search|disconnect|turn)|What would you like to do|Install updates now' $f"
done

# ---- Routing: cable (metric 100) before Wi-Fi (600) before simulated networks
NMC=/etc/NetworkManager/conf.d/20-simpleos-route-metric.conf
check "NetworkManager: route metrics missing" "[ -f $NMC ]"
# (--intern-config: --print-config also writes this file, by default into /var/lib/NetworkManager of the image, #272)
check "NetworkManager: Ethernet not metric 100" \
      "NetworkManager --intern-config=$VERIFY_TMP/nm-intern.conf --print-config 2>/dev/null | awk '/^\\[connection-simpleos-ethernet\\]/{f=1;next} /^\\[/{f=0} f' | grep -qx 'ipv4.route-metric=100'"
check "NetworkManager: Wi-Fi not metric 600" \
      "NetworkManager --intern-config=$VERIFY_TMP/nm-intern.conf --print-config 2>/dev/null | awk '/^\\[connection-simpleos-wifi\\]/{f=1;next} /^\\[/{f=0} f' | grep -qx 'ipv4.route-metric=600'"
check "NetworkManager: Ethernet rule does not apply to cable" \
      "NetworkManager --intern-config=$VERIFY_TMP/nm-intern.conf --print-config 2>/dev/null | awk '/^\\[connection-simpleos-ethernet\\]/{f=1;next} /^\\[/{f=0} f' | grep -qx 'match-device=type:ethernet'"
NI=/usr/local/bin/simpleos-netinfo
hcase "$NI --panel" "several default routes: the lowest metric wins" "" "NET=eth ROUTES=multi" "" \
    'grep -q "Device:  eth0" $S/out && grep -q "Gateway: 10.0.2.2" $S/out && grep -q "10.0.2.15" $S/out'
hcase "$W" "unmanaged cable + simulated networks: cable is active" "" "NET=offline ROUTES=multi" "-" \
    '[ "$(row 0 1)" = "Connected: Ethernet" ]'

# ---- Welcome page: its own WebKit window, never the default browser, localhost without a proxy
WV=/usr/local/lib/simpleos/welcome-viewer
WS=/usr/local/bin/simpleos-welcome
check "Welcome: $WV missing or not executable" "[ -x $WV ]"
check "Welcome: $WV Python syntax error" "python3 -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' $WV"
check "Welcome: WebKit bindings (gir1.2-webkit2-4.1) missing" "dpkg-query -W -f='\${Status}' gir1.2-webkit2-4.1 2>/dev/null | grep -q 'install ok installed'"
check "Welcome: window/page not available (--probe)" "env -u DISPLAY python3 $WV --probe >/dev/null 2>&1"
check "Welcome: launcher uses the default browser" "! grep -qE '^[^#]*(xdg-open|simpleos-browser|\\\$BROWSER|sensible-browser|x-www-browser)' $WS"
check "Welcome: launcher does not set NO_PROXY for localhost" "grep -q 'NO_PROXY=\"localhost,127.0.0.1,::1' $WS"
check "Welcome: session does not set NO_PROXY for localhost" "sh -c '. /etc/X11/Xsession.d/85simpleos-noproxy; case \",\$NO_PROXY,\" in *,127.0.0.1,*) exit 0 ;; esac; exit 1'"
# Dummies: browsers log their call including NO_PROXY; python3 (real) without a screen -> the viewer reports 3
for b in firefox-esr chromium mullvad-browser flatpak sensible-browser x-www-browser; do
    printf '#!/bin/sh\necho "%s $* NO_PROXY=$NO_PROXY" >> "$WT/browser"\n' "$b" > "$wt/mock/$b"
done
chmod 0755 "$wt/mock/"*
HPY=1
hcase "$WS" "BROWSER=mullvad-browser, proxy dead: never the default browser" "" \
      "BROWSER=mullvad-browser http_proxy=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9" "" \
    'grep -q "^firefox-esr --new-window file:///usr/share/simpleos/welcome.html NO_PROXY=localhost,127.0.0.1,::1" $S/browser &&
     ! grep -qE "^(mullvad-browser|flatpak|sensible-browser|x-www-browser)" $S/browser && [ ! -e $S/opened ]'
hcase "$WS" "Mullvad chosen, Firefox removed -> Chromium" "firefox-esr" "BROWSER=mullvad-browser" "" \
    'grep -q "^chromium --app=file:///usr/share/simpleos/welcome.html" $S/browser && ! grep -q "^mullvad" $S/browser'
hcase "$WS" "no browser, no WebKit screen -> notification with the path" "firefox-esr chromium" "BROWSER=mullvad-browser" "" \
    'grep -q "/usr/share/simpleos/welcome.html" $S/notify && [ ! -s $S/browser ]'
HPY=
rm -rf "${wt:?}"
check "Wi-Fi launcher missing (absolute path)" "grep -qx 'Exec=/usr/local/bin/simpleos-wifi' /usr/share/applications/simpleos-wifi.desktop"
# (network info → its last row opens the Wi-Fi menu: part 25 runs it)
check "simpleos-setup does not start the setup wizard" "grep -q 'exec /usr/local/bin/simpleos-welcome-wizard' /usr/local/bin/simpleos-setup"

# Welcome page: sections and core content
WEL=/usr/share/simpleos/welcome.html
for id in start keys tools; do
    check "welcome.html: section #$id missing" "grep -q 'id=\"$id\"' $WEL"
done
for txt in 'Menu → Help → Setup Wizard' 'Menu → Software Center' 'Settings → Appearance &amp; Wallpaper → Taskbar' \
           '<code>simpleos-netinfo --text</code>' \
           '<kbd>Enter</kbd>' '<kbd>B</kbd>' '<kbd>E</kbd>' '<kbd>H</kbd>' '<kbd>I</kbd>' '<kbd>X</kbd>' '<kbd>N</kbd>'; do
    check "welcome.html: '$txt' missing" "grep -qF '$txt' $WEL"
done
# #162: beginners were told to type commands (simpleos-wifi, simpleos-setup) for things that work with clicks
# #223: each help page is one self-contained file, so the style is in all six of them – a change must reach every one
page_styles() { for w in "$1"/welcome*.html "$1"/windows-programs*.html; do
    sed -n '/<style>/,/<\/style>/p' "$w" | grep . | md5sum; done | sort | uniq -c | sed 's/^ *//; s/ .*//' | tr '\n' ' '; }
check "help pages: the six pages do not have the same style" "[ \"\$(page_styles /usr/share/simpleos)\" = '6 ' ] && grep -q '<style>' $WEL"
for w in $WEL /usr/share/simpleos/welcome.de.html /usr/share/simpleos/welcome.fr.html; do
    check "$w: terminal commands for beginners (#162)" \
          "! grep -qE '<code>(simpleos-wifi|simpleos-setup|simpleos-taskbar-select|obconf)</code>' $w && [ \$(grep -o '<code>' $w | wc -l) -le 3 ] && [ \$(grep -c '</ol>' $w) = 1 ]"
done
check "welcome.html: keyboard shortcuts not as a table" "grep -q '<table>' $WEL && grep -q '<th scope=\"col\">' $WEL"
check "welcome.html: not Catppuccin Mocha (#1e1e2e/#cdd6f4)" "grep -q -- '--base:#1e1e2e' $WEL && grep -q -- '--text:#cdd6f4' $WEL"
check "welcome.html: gradients/animations (the page should be flat)" "! grep -qE 'gradient|transition|transform|box-shadow' $WEL"
check "welcome.html: marketing phrases" "! grep -qiE 'ultimate|seamless|experience|effortless|blazing|supercharge|unleash' $WEL"
check "welcome.html: menu path Help does not match menu.xml" "grep -q 'label=\"Welcome to Simple OS\"' /etc/skel/.config/openbox/menu.xml && grep -q 'Help → Welcome to Simple OS' $WEL"
check "welcome.html: logo path wrong" "grep -q 'src=\"logo.png\"' $WEL && [ -s /usr/share/simpleos/logo.png ]"
check "welcome.html: external resources (the page must work offline)" "! grep -qE '(src|href)=\"https?:' $WEL"

# Bootloader (Calamares job bootloader-config): our own script instead of the Debian original, GRUB for BIOS + UEFI
# preinstalled, metapackages offline as .deb, all called commands present
BLC=/usr/share/calamares/helpers/calamares-bootloader-config
check "$BLC missing or not executable" "[ -x $BLC ]"
check "$BLC is not the Simple OS version (the Debian original needs a package pool)" "grep -q '^# Simple OS' $BLC"
check "$BLC: shell syntax error" "bash -n $BLC"
check "Calamares: module bootloader-config does not call $BLC" "grep -q '\"$BLC\"' /usr/lib/calamares/modules/bootloader-config/module.desc"
check "Calamares: bootloader-config not before bootloader" "awk '/^  - bootloader-config\$/{c=NR} /^  - bootloader\$/{b=NR} END{exit !(c && b && c < b)}' /etc/calamares/settings.conf"
# Encrypted installations: what Calamares writes into /etc/crypttab does not start as it is (crypttab-setup, fstab comes first)
CTS=/usr/local/lib/simpleos/crypttab-setup
check "$BLC does not call $CTS, or fstab (it writes crypttab) comes later" \
      "grep -qF '$CTS \"\$CHROOT\"' $BLC &&
       awk '/^  - fstab\$/{f=NR} /^  - bootloader-config\$/{c=NR} END{exit !(f && c && f < c)}' /etc/calamares/settings.conf"
ct=$(mktemp -d); mkdir -p "$ct/etc"
ctrun() { sh $CTS "$ct" > "$ct/out" 2>&1; }
ctline() { awk -v n="$1" '$1 == n { print $3 " " $4 }' "$ct/etc/crypttab"; }
ctboot='UUID=b0 /boot ext4 defaults,noatime 0 2'
ctroot='/dev/mapper/luks-r / ext4 defaults,noatime 0 1'
ctswap='/dev/mapper/luks-s swap swap defaults 0 0'
# with /boot outside: Calamares gives the swap "none" as a key file for /bin/cat – it never opens. One password for both
printf '%s\n' "$ctboot" "$ctroot" "$ctswap" > "$ct/etc/fstab"
printf '# <name> <device> <password> <options>\nluks-r UUID=1 none \nluks-s UUID=2 none luks,discard,keyscript=/bin/cat\n' > "$ct/etc/crypttab"
check "crypttab: /boot outside, system and swap: not opened with one password (or the swap not in the initramfs)" \
      "ctrun && [ \"\$(ctline luks-r)\" = 'none luks,discard,tries=0,keyscript=decrypt_keyctl' ] &&
       [ \"\$(ctline luks-s)\" = 'none luks,discard,tries=0,keyscript=decrypt_keyctl,initramfs' ] && grep -q '^# <name>' $ct/etc/crypttab"
check "crypttab: a second run changes it again" "cp $ct/etc/crypttab $ct/one && ctrun && cmp -s $ct/one $ct/etc/crypttab"
check "crypttab: the script for one password is not in the image" "[ -x /lib/cryptsetup/scripts/decrypt_keyctl ]"
# only the system: the plain question ("Please unlock disk …")
printf '%s\n' "$ctboot" "$ctroot" > "$ct/etc/fstab"; printf 'luks-r UUID=1 none \n' > "$ct/etc/crypttab"
check "crypttab: /boot outside, only the system encrypted" "ctrun && [ \"\$(ctline luks-r)\" = 'none luks,discard,tries=0' ]"
# tries=0: after 3 wrong passwords Debian wrote "ERROR: luks-<36 characters>: maximum number of tries exceeded" and began anew
check "disk password: Debian's script does not know tries=0 (ask until it is right) any more" \
      "dpkg-deb --fsys-tarfile /usr/share/simpleos/bootloader-debs/cryptsetup-initramfs_*.deb | tar -xO ./usr/share/initramfs-tools/scripts/local-top/cryptroot |
       grep -F 'while [ \$maxtries -le 0 ] ||' > /dev/null"
# another encrypted partition (partitioned by hand) is opened by systemd: no key file that is not there
printf '%s\n' "$ctboot" "$ctroot" '/dev/mapper/luks-h /home ext4 defaults 0 2' > "$ct/etc/fstab"
printf 'luks-r UUID=1 none \nluks-h UUID=3 none luks,discard,keyscript=/bin/cat\n' > "$ct/etc/crypttab"
check "crypttab: /boot outside, encrypted /home never opens" "ctrun && [ \"\$(ctline luks-h)\" = 'none luks,discard' ]"
# /boot inside (GRUB opens the disk, the key file is in the initramfs): stays, only the swap goes into the initramfs – without
# it every start waited ~30 s for the resume device
printf '%s\n' "$ctroot" "$ctswap" > "$ct/etc/fstab"
printf 'luks-r UUID=1 /crypto_keyfile.bin luks,discard,keyscript=/bin/cat\nluks-s UUID=2 /crypto_keyfile.bin luks,discard,keyscript=/bin/cat\n' > "$ct/etc/crypttab"
check "crypttab: /boot inside: changed, or the swap is not in the initramfs (encrypted installations start 30 s slower)" \
      "ctrun && [ \"\$(ctline luks-r)\" = '/crypto_keyfile.bin luks,discard,keyscript=/bin/cat' ] &&
       [ \"\$(ctline luks-s)\" = '/crypto_keyfile.bin luks,discard,keyscript=/bin/cat,initramfs' ]"
check "crypttab: fails without a crypttab" "rm -f $ct/etc/crypttab && ctrun && [ ! -e $ct/etc/crypttab ]"
rm -rf "${ct:?}"
# The question for the disk password at the start of the computer: with the layout from the installer (#277)
for c in setupcon ckbcomp loadkeys; do
    check "program $c missing (keyboard layout at the disk password, keyboard picture in the installer)" "command -v $c >/dev/null"
done
# os-prober in /etc/default/grub.d: every GRUB update from Debian turns an os-prober line in /etc/default/grub "off" again
# (grub-pc.config sets grub2/enable_os_prober=false for ANY GRUB_DISABLE_OS_PROBER line) -> other systems vanished
OPC=/etc/default/grub.d/simpleos-os-prober.cfg
check "GRUB: os-prober not switched on in $OPC (other systems vanish from the menu at the next GRUB update)" \
      "grep -qx 'GRUB_DISABLE_OS_PROBER=false' $OPC && [ \"\$(sh -c '. /etc/default/grub; . $OPC; echo \$GRUB_DISABLE_OS_PROBER')\" = false ]"
check "$BLC writes an os-prober line into /etc/default/grub (GRUB updates switch it off again)" \
      "! grep -q 'GRUB_DISABLE_OS_PROBER.*GRUB_DEFAULT_FILE' $BLC && grep -q 'simpleos-os-prober.cfg' $BLC &&
       ! grep -q 'GRUB_DISABLE_OS_PROBER' /etc/default/grub"
MIG5=/usr/share/simpleos/edition/migrations/system/050-os-prober
op=$(mktemp -d)
printf '#!/bin/sh\necho run >> "%s/update"\n' "$op" > "$op/update-grub"; chmod 0755 "$op/update-grub"
check "migration 050-os-prober: GRUB menu not rebuilt (other systems stay missing until the next kernel update)" \
      "[ -x $MIG5 ] && : > $op/grub.cfg && SIMPLEOS_GRUB_CFG=$op/grub.cfg SIMPLEOS_UPDATE_GRUB=$op/update-grub sh $MIG5 && [ -s $op/update ]"
check "migration 050-os-prober: runs update-grub without a GRUB menu" \
      "rm -f $op/update && SIMPLEOS_GRUB_CFG=$op/none SIMPLEOS_UPDATE_GRUB=$op/update-grub sh $MIG5 && [ ! -e $op/update ]"
rm -rf "${op:?}"
for pkg in grub-common grub2-common grub-pc-bin grub-efi-amd64-bin os-prober efibootmgr ucf cryptsetup keyutils \
           initramfs-tools; do
    check "package $pkg not installed" "dpkg-query -W -f='\${Status}' $pkg 2>/dev/null | grep -q 'install ok installed'"
done
for c in grub-install grub-mkconfig grub-probe update-grub efibootmgr os-prober dpkg findmnt chroot keyctl \
         update-initramfs; do
    check "program $c missing" "command -v $c >/dev/null"
done
check "GRUB modules for BIOS (i386-pc) missing" "[ -f /usr/lib/grub/i386-pc/modinfo.sh ]"
check "GRUB modules for UEFI (x86_64-efi) missing" "[ -f /usr/lib/grub/x86_64-efi/modinfo.sh ]"
DEBS=/usr/share/simpleos/bootloader-debs
GRUB_VER=$(dpkg-query -W -f='${Version}' grub-pc-bin 2>/dev/null || true)
for pkg in grub-pc grub-efi-amd64 cryptsetup-initramfs; do
    deb=$(ls "$DEBS/${pkg}"_*.deb 2>/dev/null | head -n1)
    check "offline package $pkg missing in $DEBS" "[ -s '$deb' ]"
    [ -s "$deb" ] || continue
    check "offline package $pkg damaged" "dpkg-deb -I '$deb' >/dev/null 2>&1"
    # Simulation: apart from the package itself nothing may be installed in addition (the target system is offline)
    check "offline package $pkg needs dependencies that are not preinstalled" \
          "sim=\$(apt-get -s --no-install-recommends install '$deb' 2>/dev/null) && [ -z \"\$(echo \"\$sim\" | awk '/^Inst /{print \$2}' | grep -vx '$pkg')\" ]"
done
for pkg in grub-pc grub-efi-amd64; do
    check "offline package $pkg does not match grub-pc-bin $GRUB_VER" "[ \"\$(dpkg-deb -f $DEBS/${pkg}_*.deb Version 2>/dev/null)\" = '$GRUB_VER' ]"
done
check "simpleos-post-install does not clean up $DEBS" "grep -q 'rm -rf $DEBS' /usr/local/sbin/simpleos-post-install"

