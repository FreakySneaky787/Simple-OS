new_sandbox; helper_mocks   # this part's own $wt and dummies (01-sandbox.sh, #222)
sound_mocks; display_mocks; bt_mocks
# ---- Control Center + Software Center (Python/GTK3): logic with the dummies, then real windows via
#      GTK Broadway (without a screen) – open every page/category once, no Python exception
for f in $CC $CCUI $SC; do
    check "$f: Python syntax error" "python3 -c 'import ast, sys; ast.parse(open(sys.argv[1]).read())' $f"
done
# Control Center → Display → Scale (#41) reads simpleos-scale --status (dummy: also builds the card in the self-test below)
printf '#!/bin/sh\n[ "$1" = --status ] && printf "setting=auto\\nscale=200\\nrecommended=200\\n"\nexit 0\n' > "$wt/mock/simpleos-scale"
chmod 0755 "$wt/mock/simpleos-scale"
check "Control Center → Display: scale not read or choices wrong" "ccpy python3 -c \"$CCL
assert c.scale_status() == {'setting': 'auto', 'scale': '200', 'recommended': '200'}, c.scale_status()
assert [k for k, _t in c.SCALES] == ['100', '125', '150', '200']\""
check "Control Center: a resolution change does not keep the taskbar at the display scale" \
      "da=\$(mktemp -d) && for t in xrandr simpleos-scale simpleos-display simpleos-wallpaper; do printf '#!/bin/sh\\necho \"%s \$*\" >> %s/calls\\n' \$t \$da > \$da/\$t; chmod 0755 \$da/\$t; done &&
       env PATH=\$da:\$PATH python3 -c \"$CCL; c.sound_display.DISPLAY_TOOL = '\$da/simpleos-display'
c.display_applied(False, ['--output', 'eDP-1', '--mode', '1920x1080'])
c.display_applied(True, None)\" &&
       [ \"\$(cat \$da/calls)\" = \"\$(printf '%s\\n' 'xrandr --output eDP-1 --mode 1920x1080' 'simpleos-scale --refresh' 'simpleos-wallpaper --redraw' 'simpleos-display --save' 'simpleos-scale --refresh' 'simpleos-wallpaper --redraw')\" ] && rm -rf \$da"
check "Control Center: sound outputs read incorrectly" "ccpy PHONES=1 python3 -c \"$CCL
o = c.outputs()
assert o == [('alsa_output.pci.analog-stereo', 'analog-output-speaker', 'Built-in Audio – Speakers', True),
             ('alsa_output.pci.analog-stereo', 'analog-output-headphones', 'Built-in Audio – Headphones', False),
             ('alsa_output.pci.hdmi-stereo', 'hdmi-output-0', 'HDMI Audio', False)], o
assert c.volume() == 50 and not c.muted()\""
check "Control Center: reads the sound outputs itself instead of through simpleos-volume --outputs (#212)" \
      "vo=\$(mktemp -d) && printf '#!/bin/sh\\nexit 1\\n' > \$vo/pactl && printf '#!/bin/sh\\necho \"\$*\" >> %s/calls\\n[ \"\$1\" = --outputs ] && printf \"s1\\\\tp1\\\\tSpeakers\\\\t1\\\\n\"\\nexit 0\\n' \$vo > \$vo/vol &&
       chmod 0755 \$vo/pactl \$vo/vol && env PATH=\$vo:\$PATH python3 -c \"$CCL; c.sound_display.VOLUME = '\$vo/vol'
assert c.outputs() == [('s1', 'p1', 'Speakers', True)], c.outputs(); assert c.switch_output('s2', 'p2')\" &&
       grep -qx -- '--switch s2 p2' \$vo/calls; r=\$?; rm -rf \$vo; [ \$r = 0 ]"
check "Control Center: switch output" "ccpy python3 -c \"$CCL; assert c.switch_output('alsa_output.pci.hdmi-stereo', 'hdmi-output-0')\" &&
      grep -qx 'pactl move-sink-input 13 alsa_output.pci.hdmi-stereo' $S/pactl"
# #211: the page reads, names, groups and lays out the screens through simpleos-display (one implementation with Super+P)
check "Control Center → Display: screens, rates, names or layouts read wrong (through simpleos-display, #211)" "ccpy XR=dual python3 -c \"$CCL
s = c.screens()
assert [(x['name'], x['mode'], x['rate'], x['primary'], x['pos'], x['label']) for x in s] == [('Virtual-1', '1920x1080', '60.00', True, '0x0', 'Screen 1'), ('HDMI-1', '1280x1024', '60.02', False, '1920x0', 'HDMI 1')], s
assert s[1]['modes'] == [('1280x1024', ['60.02', '75.02']), ('1280x720', ['60.00'])], s
assert c.layout_args('Virtual-1', 'dup') == '--output Virtual-1 --mode 1280x720 --primary --pos 0x0 --output HDMI-1 --mode 1280x720 --same-as Virtual-1'.split()
assert c.layout_args('Virtual-1', 'right') == '--output Virtual-1 --primary --output HDMI-1 --auto --right-of Virtual-1'.split()
assert c.layout_args('HDMI-1', 'only') == '--output HDMI-1 --primary --output Virtual-1 --off'.split()
assert c.layout_args('GONE-1', 'right') == [] and c.screens('') == []
assert [c.hz(r) for r in ('59.95', '143.97', '60.5')] == ['60 Hz', '144 Hz', '61 Hz']\" &&
      rm -f $wt/home/.config/simpleos/display && ccpy python3 -c \"$CCL
assert c.snapshot() == '$SNAP'.split(), c.snapshot()
assert c.save_display()\" && grep -qx -- '$SNAP' $wt/home/.config/simpleos/display && ! grep -q -- '--query' $S/xrandr"
rm -f "$wt/home/.config/simpleos/display"
# one rate per whole Hz – the current one stands for its group (#78); a resolution on two xrandr lines keeps all its
# rates; a connected screen that is off; the names, translated only as labels (#210: the xrandr prefix was translated
# and then compared – only in German/French)
xr211=$(mktemp -d); mkdir "$xr211/home"
cat > "$xr211/xrandr" <<'MOCK'
#!/bin/sh
printf '%s\n' 'Screen 0: minimum 320 x 200, current 4480 x 1440, maximum 16384 x 16384' \
  'DP-1 connected primary 2560x1440+0+0 (normal) 597mm x 336mm' '   2560x1440     59.95 +' '   2560x1440    143.97*  120.00' \
  '   1920x1080     60.00    59.95    48.00' \
  'eDP-1 connected 1920x1080+2560+0 (normal) 344mm x 194mm' '   1920x1080     60.00 +  59.95*   48.00' \
  'Virtual-1 connected (normal)' '   1024x768      60.00' 'HDMI-1 disconnected (normal)'
MOCK
printf '#!/bin/sh\n[ "$1" = -- ] && shift\nprintf "DE:%%s" "$1"\n' > "$xr211/gettext"
chmod 0755 "$xr211/xrandr" "$xr211/gettext"
check "simpleos-display --status: rates grouped wrong, a rate of a resolution on two lines lost, or a screen named wrong (#211, #78, #210)" \
      "[ \"\$(env -i HOME=$xr211/home PATH=$xr211:/usr/bin:/bin /usr/local/bin/simpleos-display --status | tr '\t\n' '|;')\" = 'DP-1|1|1|0x0|2560x1440|143.97|DisplayPort 1|2560x1440=59.95,143.97,120.00 1920x1080=60.00,48.00;eDP-1|1|0|2560x0|1920x1080|59.95|Built-in display|1920x1080=59.95,48.00;Virtual-1|0|0|0x0|||Screen 1|1024x768=60.00;' ] &&
       [ \"\$(env -i HOME=$xr211/home LANG=de_DE.UTF-8 PATH=$xr211:/usr/bin:/bin /usr/local/bin/simpleos-display --status | cut -f7 | tr '\n' '|')\" = 'DisplayPort 1|DE:Built-in display|DE:Screen 1|' ] &&
       { env -i HOME=$xr211/home PATH=$xr211:/usr/bin:/bin /usr/local/bin/simpleos-display --layout right GONE-1 2>/dev/null; [ \$? = 1 ]; } &&
       { env -i HOME=$xr211/home PATH=$xr211:/usr/bin:/bin /usr/local/bin/simpleos-display --layout sideways DP-1 2>/dev/null; [ \$? = 2 ]; }"
rm -rf "$xr211"
check "Control Center: Bluetooth read incorrectly" "ccpy python3 -c \"$CCL
assert c.bt_state() == (True, True)
d = c.bt_devices()
assert [(x[1], x[2], x[3], x[5]) for x in d] == [('WH-1000XM4', True, 'Headphones', 80), ('MX Master', False, 'Mouse', None)], d
assert c.bt_subtitle('Headphones', True, 80) == 'Headphones · Connected · Battery 80 %' and c.bt_subtitle('Mouse', False, None) == 'Mouse'
assert [x[1] for x in c.bt_scan(1)] == ['Xbox Controller']\""
check "Control Center: reads Bluetooth devices itself instead of through simpleos-bluetooth (#212)" \
      "bo=\$(mktemp -d) && for t in bluetoothctl busctl; do printf '#!/bin/sh\\nexit 1\\n' > \$bo/\$t; done &&
       printf '#!/bin/sh\\necho \"\$*\" >> %s/calls\\n[ \"\$1\" = --devices ] && printf \"AA:BB\\\\tPods\\\\t1\\\\tHeadphones\\\\t1\\\\t\\\\n\"\\nexit 0\\n' \$bo > \$bo/bt &&
       chmod 0755 \$bo/* && { env PATH=\$bo:\$PATH python3 -c \"$CCL; c.connections.BLUETOOTH = '\$bo/bt'
assert c.bt_devices() == [('AA:BB', 'Pods', True, 'Headphones', True, None)], c.bt_devices(); assert c.bt_pair('AA:BB')\" &&
       grep -qx -- '--pair AA:BB' \$bo/calls; }; r=\$?; rm -rf \$bo; [ \$r = 0 ]"
# #201: one tool call per page instead of two or three – the values come from one answer
check "Control Center: power/clock/wallpaper values read from the one answer wrongly (#201)" "python3 -c \"$CCL
p = {'screen_off': '5', 'lock': 'off', 'charge_limit': 'on'}
assert (c.screen_off(p), c.lock_idle(p), c.charge_limit(p)) == (5, False, 'on')
assert (c.screen_off({}), c.lock_idle({}), c.charge_limit({})) == (10, True, 'unsupported')
d = {'Timezone': 'Europe/Zurich', 'NTP': 'yes', 'CanNTP': 'yes', 'NTPSynchronized': 'no', 'LocalRTC': 'yes'}
assert c.clock_info(d) == ('Europe/Zurich', True, True, False) and c.local_rtc(d) and not c.local_rtc({'LocalRTC': 'no'})
assert c.dynamic_wallpaper_on('on\ntheme=off') and not c.dynamic_theme_on('on\ntheme=off') and c.dynamic_theme_on('off\ntheme=on')\""
# #201: mimeapps/defaults files are read once – but again as soon as one changes (same size, new content too)
check "Control Center: the cached default apps miss a change of mimeapps.list (#201)" "python3 -c \"$CCL
import os, tempfile, time
f = tempfile.mkstemp(dir='$wt')[1]
open(f, 'w').write('[Default Applications]\nimage/png=aaa.desktop\n')
assert c.read_defaults(f)['image/png'] == 'aaa.desktop' and c.read_defaults(f) is not c.read_defaults(f)
time.sleep(0.01); open(f, 'w').write('[Default Applications]\nimage/png=bbb.desktop\n')
assert c.read_defaults(f)['image/png'] == 'bbb.desktop', c.read_defaults(f)
os.unlink(f); assert c.read_defaults(f) == {}\""
check "Control Center: wrong without a Bluetooth adapter" "ccpy BT=none python3 -c \"$CCL; assert c.bt_state() == (False, False)\""
check "Control Center: Bluetooth page waits for bluetoothctl on a computer without an adapter (#274)" \
      "ccpy SIMPLEOS_BT_SYS=$wt/none python3 -c \"$CCL; assert c.bt_state() == (False, False)\" && [ ! -e $S/bt ]"
# Control Center → Language & Region (#42): names from iso-codes + glibc, the system's language and formats, the example
LRF=$(mktemp)
printf '#  File generated by update-locale\nLANG="de_CH.UTF-8"\nLC_TIME=de_DE.UTF-8\n' > "$LRF"
check "Control Center → Language & Region: languages, the system setting or the format example wrong" "python3 -c \"$CCL
assert 'language' in [p[0] for p in c.PAGES] and c.ALIASES['region'] == 'language'
n = c.locales()
assert n['de_CH.UTF-8'] == ('German – Deutsch', 'Switzerland') and n['en_US.UTF-8'] == ('English', 'United States'), n.get('de_CH.UTF-8')
assert n['sr_RS@latin'][1] == 'Serbia (Latin)' and n['el_GR.UTF-8'][0].startswith('Greek') and len(n) > 250, len(n)
assert len({v[0] for v in n.values() if v[0].startswith('German')}) == 1 and 'de_DE' not in n
c.region.LOCALE_FILE = c.Path('$LRF'); assert c.system_locale() == ('de_CH.UTF-8', 'de_DE.UTF-8'), c.system_locale()
c.region.LOCALE_FILE = c.Path('/nonexistent'); assert c.system_locale() == ('en_US.UTF-8', 'en_US.UTF-8')
assert c.locale_key('de_DE.utf8') == c.locale_key('de_DE.UTF-8') != c.locale_key('de_CH.UTF-8')
assert c.locale_source('ca_ES.UTF-8@valencia') == 'ca_ES@valencia' and c.locale_source('sr_RS@latin') == 'sr_RS@latin'
e = c.format_example('en_US.UTF-8')
assert e.endswith('1,234.56 · \\\$1,234.50') and ', 20' in e, e
assert c.format_example('xx_XX.UTF-8') == ''\""
rm -f "$LRF"
# Camera (#44): the size/frame rate it asks for, names, photo file names, errors in plain language; packages + launcher
CAM=/usr/local/bin/simpleos-camera
check "Camera: GStreamer for Python or the GTK picture widget missing (gir1.2-gstreamer-1.0 …)" \
      "python3 -c \"import gi; gi.require_version('Gst', '1.0'); gi.require_version('GstVideo', '1.0'); from gi.repository import Gst, GstVideo; Gst.init(None)
assert all(Gst.ElementFactory.find(e) for e in ('gtksink', 'v4l2src', 'decodebin', 'videoflip', 'jpegenc', 'appsink', 'jpegdec'))\""
check "Camera: launcher missing or wrong" "grep -qx 'Exec=/usr/local/bin/simpleos-camera' /usr/share/applications/simpleos-camera.desktop &&
       grep -qx 'Name=Camera' /usr/share/applications/simpleos-camera.desktop"
check "Camera: picture size, names or messages wrong" "python3 -c \"$PYLOAD; c = load('c', '$CAM')
raw = 'video/x-raw, format=(string)YUY2, width=(int)%d, height=(int)%d, pixel-aspect-ratio=(fraction)1/1, framerate=(fraction)%s'
jpg = 'image/jpeg, width=(int)%d, height=(int)%d, framerate=(fraction)%s'
# full size raw only at 5 fps, MJPEG 30 fps: the smooth MJPEG; raw 640x480 at 30 fps loses to MJPEG 1280x720
s = [raw % (1280, 720, '{ 10/1, 5/1 }'), raw % (640, 480, '{ 30/1, 15/1 }'), jpg % (1280, 720, '{ 30/1, 15/1 }'), jpg % (1920, 1080, '30/1')]
assert c.best_caps(s) == 'image/jpeg,width=1920,height=1080,framerate=30/1', c.best_caps(s)
assert c.best_caps(s[:3]) == 'image/jpeg,width=1280,height=720,framerate=30/1', c.best_caps(s[:3])
assert c.best_caps([raw % (1920, 1080, '5/1'), jpg % (1280, 720, '30/1')]) == 'image/jpeg,width=1280,height=720,framerate=30/1'
assert c.best_caps([raw % (3840, 2160, '30/1'), raw % (1280, 720, '30/1')]) == 'video/x-raw,format=YUY2,width=1280,height=720,framerate=30/1'
assert c.best_caps([raw % (1280, 720, '[ 1/1, 60/1 ]')]).endswith('framerate=30/1')
assert c.best_caps([raw % (640, 480, '{ 60/1, 30/1 }')]).endswith('framerate=30/1')
assert c.best_caps([]) is None and c.best_caps(['video/x-bayer, width=(int)640']) is None
assert c.camera_label('Integrated Camera: Integrated C') == 'Integrated Camera' and c.camera_label('vivid') == 'vivid'
assert c.camera_label('Logitech BRIO') == 'Logitech BRIO' and c.camera_label('') == 'Camera'
assert c.numbered(['vivid', 'vivid', 'BRIO', 'vivid']) == ['vivid', 'vivid 2', 'BRIO', 'vivid 3']
import datetime, pathlib, tempfile
d = pathlib.Path(tempfile.mkdtemp()); t = datetime.datetime(2026, 10, 29, 20, 31, 5)
assert c.photo_path(d, t).name == 'Photo 2026-10-29 20-31-05.jpg'
c.photo_path(d, t).touch(); assert c.photo_path(d, t).name == 'Photo 2026-10-29 20-31-05 (2).jpg'
assert 'in use' in c.explain('Gerät /dev/video0 ist belegt', '', 'busy')[0] and c.explain('x', '', 'gone') == c.NO_CAMERA
assert 'in use' in c.explain('Device /dev/video0 is busy')[0] and c.explain('Could not open device: No such file')[0] == c.NO_CAMERA[0]
assert 'F8' in c.NO_CAMERA[1]\""
# #171: 1.1.x saved photos in Pictures/Camera – a German system kept using it after the update, not a new "Kamera"
camh=$(mktemp -d); mkdir -p "$camh/Pictures/Camera"
check "Camera: photos go to a new translated folder although Pictures/Camera exists (#171)" \
      "env -i HOME=$camh PATH=/usr/bin:/bin python3 -c \"$PYLOAD; import pathlib; c = load('c', '$CAM')
c._ = lambda t: {'Camera': 'Kamera'}.get(t, t)
assert c.photo_dir() == pathlib.Path('$camh/Pictures/Camera'), c.photo_dir()
import shutil; shutil.rmtree('$camh/Pictures/Camera')
assert c.photo_dir() == pathlib.Path('$camh/Pictures/Kamera'), c.photo_dir()\" 2>/dev/null"
rm -rf "$camh"
check "Camera: the preview is not mirrored (videoflip)" "python3 -c \"$PYLOAD; import tempfile; c = load('c', '$CAM')
import gi; gi.require_version('Gst', '1.0'); gi.require_version('GdkPixbuf', '2.0'); from gi.repository import Gst, GdkPixbuf; Gst.init(None)
f = tempfile.mktemp(suffix='.png')
p = Gst.parse_launch('videotestsrc num-buffers=1 pattern=smpte ! ' + c.MIRROR + ' ! videoconvert ! pngenc ! filesink location=' + f)
p.set_state(Gst.State.PLAYING); p.get_bus().timed_pop_filtered(10 * Gst.SECOND, Gst.MessageType.EOS | Gst.MessageType.ERROR); p.set_state(Gst.State.NULL)
px = GdkPixbuf.Pixbuf.new_from_file(f).get_pixels()
assert px[2] > 150 and px[0] < 60, px[:3]\""
# Display scale (HiDPI, #41): the automatic percent from xrandr's pixels + millimetres (2.8K/4K laptops bigger, Full HD
# laptops unchanged, TVs that report 160x90 mm, turned screens), what --session/--set write, the xsettingsd lines, tint2's
# reference dpi, Rofi's px/font dpi, the taskbar line, the login screen, the Openbox theme
SCALE_TOOL=/usr/local/bin/simpleos-scale
HS=$(mktemp -d)
mkdir -p "$HS/home/.cache/simpleos" "$HS/bin"
cat > "$HS/bin/xrandr" <<'XRANDR'
#!/bin/sh
case "$XR" in
e16)  echo 'eDP-1 connected primary 1920x1200+0+0 (normal left inverted right x axis y axis) 344mm x 215mm' ;;
k28)  echo 'eDP-1 connected primary 2880x1800+0+0 (normal left inverted right x axis y axis) 302mm x 189mm' ;;
k25)  echo 'eDP-1 connected primary 2560x1600+0+0 (normal left inverted right x axis y axis) 345mm x 215mm' ;;
m27)  echo 'DP-1 connected primary 3840x2160+0+0 (normal left inverted right x axis y axis) 597mm x 336mm' ;;
rot)  echo 'eDP-1 connected primary 1800x2880+0+0 left (normal left inverted right x axis y axis) 302mm x 189mm' ;;
tv)   echo 'HDMI-1 connected primary 1920x1080+0+0 (normal left inverted right x axis y axis) 160mm x 90mm' ;;
nomm) echo 'Virtual-1 connected primary 2880x1800+0+0 (normal left inverted right x axis y axis) 0mm x 0mm' ;;
dual) echo 'eDP-1 connected 1920x1200+0+0 (normal left inverted right x axis y axis) 344mm x 215mm'
      echo 'DP-1 connected primary 3840x2160+1920+0 (normal left inverted right x axis y axis) 527mm x 296mm' ;;
off)  echo 'DP-2 connected (normal left inverted right x axis y axis)'
      echo 'eDP-1 connected 2880x1800+0+0 (normal left inverted right x axis y axis) 302mm x 189mm' ;;
esac
XRANDR
printf '#!/bin/sh\ncat > "$HS_OUT/xrdb"\n' > "$HS/bin/xrdb"
printf '#!/bin/sh\nfor a do printf "[%%s]\\n" "$a"; done\n' > "$HS/bin/realrofi"
chmod 0755 "$HS/bin/"*
hsx() { env -u DISPLAY HOME="$HS/home" HS_OUT="$HS" SIMPLEOS_XRANDR="$HS/bin/xrandr" SIMPLEOS_XRDB="$HS/bin/xrdb" "$@"; }
HSC=$HS/home/.cache/simpleos/scale
for t in e16:100 k28:200 k25:150 m27:100 rot:200 tv:100 nomm:100 dual:150 off:200 none:100; do
    check "simpleos-scale: automatic scale for the screen '${t%%:*}' is not ${t#*:} %" "[ \"\$(XR=${t%%:*} hsx $SCALE_TOOL --recommended)\" = ${t#*:} ]"
done
check "simpleos-scale --session: Xft.dpi, cursor size or the session cache wrong (automatic on a 16\" 2560x1600 screen)" \
      "XR=k25 hsx $SCALE_TOOL --session && grep -qx 'Xft.dpi: 144' $HS/xrdb && grep -qx 'Xcursor.size: 36' $HS/xrdb &&
       grep -qx 'percent=150' $HSC && grep -qx 'tint2_ref=126.00' $HSC && [ \"\$(hsx $SCALE_TOOL --tint2-ref)\" = 126.00 ]"
check "simpleos-scale --set: the restarted dunst is not paused again with Do Not Disturb on (#265)" \
      "mkdir -p $HS/dn && for t in simpleos-theme simpleos-taskbar-select openbox pkill simpleos-dunst xsetroot; do printf '#!/bin/sh\\nexit 0\\n' > $HS/dn/\$t; done &&
       printf '#!/bin/sh\\necho on\\n' > $HS/dn/simpleos-dnd && printf '#!/bin/sh\\necho \"\$*\" >> %s/dunstctl\\n[ \"\$1\" = is-paused ] && echo true\\nexit 0\\n' $HS > $HS/dn/dunstctl &&
       chmod 0755 $HS/dn/* && DISPLAY=:9 HOME=$HS/home HS_OUT=$HS SIMPLEOS_XRANDR=$HS/bin/xrandr SIMPLEOS_XRDB=$HS/bin/xrdb XR=k25 PATH=$HS/dn:\$PATH $SCALE_TOOL --set 150 >/dev/null 2>&1;
       for i in 1 2 3 4 5 6; do grep -qsx 'set-paused true' $HS/dunstctl && break; sleep 0.5; done; grep -qx 'set-paused true' $HS/dunstctl"
check "simpleos-scale --set: an invalid value accepted" \
      "! hsx $SCALE_TOOL --set 175 >/dev/null 2>&1 && ! hsx $SCALE_TOOL --set 'auto;x' >/dev/null 2>&1 && ! hsx $SCALE_TOOL --bogus >/dev/null 2>&1"
check "simpleos-scale --set 200: setting, cache or X resources wrong" \
      "XR=nomm hsx $SCALE_TOOL --set 200 >/dev/null && grep -qx 'scale=200' $HS/home/.config/simpleos/scale && grep -qx 'percent=200' $HSC &&
       grep -qx 'tint2_ref=48.00' $HSC && grep -qx 'Xft.dpi: 192' $HS/xrdb && [ \"\$(hsx $SCALE_TOOL --percent)\" = 200 ] &&
       hsx $SCALE_TOOL --status | grep -qx 'setting=200'"
check "simpleos-scale --xsettings: GTK not twice as big at 200 % (window scale 2, the text must not double twice)" \
      "hsx $SCALE_TOOL --xsettings > $HS/xs && grep -qx 'Gdk/WindowScalingFactor 2' $HS/xs && grep -qx 'Xft/DPI 196608' $HS/xs &&
       grep -qx 'Gdk/UnscaledDPI 98304' $HS/xs && grep -qx 'Gtk/CursorThemeSize 48' $HS/xs"
check "simpleos-scale --set auto on a Full HD laptop: not exactly as before (Xft.dpi 96, GTK 1x, taskbar option off)" \
      "XR=e16 hsx $SCALE_TOOL --set auto >/dev/null && grep -qx 'scale=auto' $HS/home/.config/simpleos/scale && grep -qx 'percent=100' $HSC &&
       grep -qx 'tint2_ref=0' $HSC && grep -qx 'Xft.dpi: 96' $HS/xrdb && grep -qx 'Xcursor.size: 24' $HS/xrdb &&
       hsx $SCALE_TOOL --xsettings | grep -qx 'Gdk/WindowScalingFactor 1' && hsx $SCALE_TOOL --xsettings | grep -qx 'Xft/DPI 98304'"
check "simpleos-scale --tint2-ref: not tint2's own dpi (per axis int(pixels / mm * 25.4), the larger one) / scale" \
      "printf 'percent=200\n' > $HSC && [ \"\$(XR=k28 hsx $SCALE_TOOL --tint2-ref)\" = 121.00 ] && [ \"\$(XR=rot hsx $SCALE_TOOL --tint2-ref)\" = 193.50 ] &&
       printf 'percent=150\n' > $HSC && [ \"\$(XR=nomm hsx $SCALE_TOOL --tint2-ref)\" = 64.00 ]"
check "simpleos-scale --refresh: does something at 100 %" "printf 'percent=100\ntint2_ref=0\n' > $HSC && XR=k28 hsx $SCALE_TOOL --refresh && grep -qx 'tint2_ref=0' $HSC"
# Rofi: the wrapper in /usr/local/bin comes first; at 100 % it hands everything over unchanged
RW=/usr/local/bin/rofi
mkdir -p "$HS/home/.config/rofi" && cp /etc/skel/.config/rofi/config.rasi "$HS/home/.config/rofi/"
check "rofi wrapper: not the Rofi that the menus start (PATH)" "[ \"\$(PATH=/usr/local/bin:/usr/bin:/bin command -v rofi)\" = $RW ]"
check "rofi wrapper: changes something at 100 %" \
      "printf 'percent=100\n' > $HSC && [ \"\$(HOME=$HS/home SIMPLEOS_ROFI=$HS/bin/realrofi $RW -dmenu -theme-str 'window { width: 440px; }')\" = '[-dmenu]
[-theme-str]
[window { width: 440px; }]' ]"
check "rofi wrapper: font dpi or px sizes not scaled at 150 % (or text outside the theme changed)" \
      "printf 'percent=150\n' > $HSC && HOME=$HS/home SIMPLEOS_ROFI=$HS/bin/realrofi $RW -p 'A 10px label' -theme-str 'window { width: 440px; x-offset: -12px; }' > $HS/rofi.out &&
       grep -qxF '[144]' $HS/rofi.out && grep -qxF '[window { width: 660px; x-offset: -18px; }]' $HS/rofi.out && grep -qxF '[A 10px label]' $HS/rofi.out &&
       grep -qxF '[$HS/home/.cache/simpleos/rofi-150.rasi]' $HS/rofi.out && grep -q 'width: *900px;' $HS/home/.cache/simpleos/rofi-150.rasi"
check "rofi wrapper: Rofi missing without an error (sos_rofi shows its notification only on 'error')" \
      "out=\$(HOME=$HS/home SIMPLEOS_ROFI=/nonexistent $RW -dmenu 2>&1); [ \$? -eq 127 ] && printf '%s' \"\$out\" | grep -q error"
# Rofi makes its window only as high as -mesg before Rofi's own line breaks: a wrapped text covered the first row and hid
# the last one ("Shut down anyway" in German). The wrapper breaks the lines; measured here with the menu's own font
cat > "$HS/mesg.py" <<'MESG'
import html, os, re, subprocess, sys
import cairo, gi
gi.require_version("Pango", "1.0"); gi.require_version("PangoCairo", "1.0")
from gi.repository import Pango, PangoCairo
layout = PangoCairo.create_layout(cairo.Context(cairo.ImageSurface(cairo.FORMAT_ARGB32, 9, 9)))
layout.set_font_description(Pango.FontDescription("Inter 11"))
def rofi(*args):
    return subprocess.run([sys.argv[1], *args], env=dict(os.environ, SIMPLEOS_ROFI=sys.argv[2]), capture_output=True, text=True).stdout
dim = "<span alpha='55%'>{}</span>".format
long = ("<b>Simple OS installiert gerade Updates oder Software</b>\nWarte, bis es fertig ist. Wenn du es jetzt abbrichst, kann das "
        "System halb aktualisiert zurückbleiben.",
        "<b>L’installateur travaille encore</b>\nAttendez qu’il ait terminé. L’arrêter maintenant peut empêcher les systèmes de ce disque de démarrer.",
        "<b>Problem melden</b>\n" + dim("Namen, Netzwerknamen und Adressen werden ersetzt, wo sie gefunden werden – bitte lies die Datei durch, bevor du sie veröffentlichst."),
        "<b>A&amp;B &lt;WLAN&gt; in der Wohnung im ersten Stock links</b>   " + dim("WWWW MMMM @@@@ %%%% WWWW MMMM @@@@ %%%% WWWW MMMM"))
for text in long:
    for width in (420, 560):
        out = rofi("-dmenu", "-mesg", text, "-markup", "-theme-str", f"window {{ width: {width}px; location: center; }} listview {{ lines: 2; }}")
        got = re.search(r"\[-mesg\]\n\[(.*?)\]\n\[-markup\]", out, re.S).group(1)
        assert got.replace("\n", " ") == text.replace("\n", " "), got          # nothing but line breaks changed
        layout.set_markup(got, -1); wide = layout.get_pixel_size()[0]
        assert wide <= width - 52, (width, wide, got)      # each side: border 1, Rofi's own 5, mainbox 14, message 6
        assert got.count("\n") <= text.count("\n") + 1 + len(html.unescape(re.sub("<[^>]*>", "", text))) * 9 // (width - 52), got
short = "<b>Bluetooth</b>   " + dim("an")
assert f"[{short}]\n" in rofi("-mesg", short, "-theme-str", "window { width: 420px; }")
assert "[-x]\n[-mesg]\n" in rofi("-x", "-mesg", "")
MESG
for p in 100 150; do
    check "rofi wrapper: long text not broken into lines that fit, or a short one changed ($p %)" \
          "printf 'percent=$p\n' > $HSC && HOME=$HS/home PYTHONIOENCODING=utf-8 LANG=C.UTF-8 python3 $HS/mesg.py $RW $HS/bin/realrofi"
done
# Taskbar: tint2 scales by monitor dpi / scale_relative_to_dpi; an older tint2rc gets the line in its Panel section
check "taskbar: scale_relative_to_dpi missing in the shipped tint2rc (0 = off)" "grep -qx 'scale_relative_to_dpi = 0' /etc/skel/.config/tint2/tint2rc"
mkdir -p "$HS/tb/.config/tint2" "$HS/tbin"
printf '#!/bin/sh\necho 121.00\n' > "$HS/tbin/simpleos-scale"; chmod 0755 "$HS/tbin/simpleos-scale"
grep -v '^scale_relative_to_dpi' /etc/skel/.config/tint2/tint2rc > "$HS/tb/.config/tint2/tint2rc"
check "taskbar: the display scale does not reach tint2 (older tint2rc without the line)" \
      "env -u DISPLAY HOME=$HS/tb PATH=$HS/tbin:/usr/local/bin:/usr/bin:/bin SIMPLEOS_DATE_FMT= /usr/local/bin/simpleos-taskbar-select --apply >/dev/null 2>&1 &&
       [ \"\$(grep -c '^scale_relative_to_dpi = 121.00\$' $HS/tb/.config/tint2/tint2rc)\" -eq 1 ] &&
       awk '/^#---- Panel/ { p = 1 } /^#---- Taskbar/ { exit } p && /^scale_relative_to_dpi/ { f = 1 } END { exit !f }' $HS/tb/.config/tint2/tint2rc"
# "Large" taskbar (asked for on Bluesky: the clock too small for older eyes): higher bar, bigger clock/texts, the flyouts
# above it; back to "Full" = the shipped file again
cp /etc/skel/.config/tint2/tint2rc "$HS/tb/.config/tint2/tint2rc"
check "taskbar: size Large not higher with a bigger clock, or not exactly back with Full" \
      "env -u DISPLAY HOME=$HS/tb PATH=$HS/tbin:/usr/local/bin:/usr/bin:/bin SIMPLEOS_DATE_FMT= /usr/local/bin/simpleos-taskbar-select --set size=large >/dev/null 2>&1 &&
       grep -qx 'panel_size = 100% 48' $HS/tb/.config/tint2/tint2rc && grep -qx 'time1_font = Inter Semibold 12' $HS/tb/.config/tint2/tint2rc &&
       grep -qx 'time2_font = Inter 10' $HS/tb/.config/tint2/tint2rc && grep -qx 'systray_icon_size = 22' $HS/tb/.config/tint2/tint2rc &&
       HOME=$HS/tb sh -c '. /usr/local/lib/simpleos/common.sh; SOS_CORNER=1 sos_position' | grep -q 'y-offset: -68px' &&
       env -u DISPLAY HOME=$HS/tb PATH=/usr/bin:/bin SIMPLEOS_DATE_FMT= /usr/local/bin/simpleos-taskbar-select --set size=full >/dev/null 2>&1 &&
       cmp -s /etc/skel/.config/tint2/tint2rc $HS/tb/.config/tint2/tint2rc &&
       HOME=$HS/tb sh -c '. /usr/local/lib/simpleos/common.sh; SOS_CORNER=1 sos_position' | grep -q 'y-offset: -60px'"
# Signing in with a full disk (VM 2026-12-22): Debian's Xsession ends at its first line to ~/.xsession-errors, the password
# was accepted and the login screen came back. session-wrapper moves the log and the temporary files to memory – only
# then; the command is passed on as it is, and the next sign-in with free space is a normal one
SWR=/usr/local/lib/simpleos/session-wrapper
swt=$(mktemp -d); mkdir -p "$swt/home" "$swt/run"
printf '#!/bin/sh\nprintf "%%s|" "$TMPDIR" "$SSH_AUTH_SOCK" "$#" "$@"\n' > "$swt/xsession"; chmod 0755 "$swt/xsession"
swr() { $ENV -i PATH=/usr/bin:/bin SIMPLEOS_XSESSION="$swt/xsession" XDG_RUNTIME_DIR="$swt/run" HOME="$1" sh $SWR "openbox session" b; }
check "login: session-wrapper not used, or its folder's Xsession is not Debian's" \
      "grep -qx 'session-wrapper=$SWR' /etc/lightdm/lightdm.conf.d/10_simpleos.conf && [ -x /etc/X11/Xsession ] &&
       ! grep -rhs '^session-wrapper=' /etc/lightdm/lightdm.conf | grep -q ."
check "login: session-wrapper changes a normal sign-in" "[ \"\$(swr $swt/home)\" = '||2|openbox session|b|' ]"
check "login: with a full disk the login screen comes right back (session log and temporary files not in memory)" \
      "[ \"\$(swr /proc/none)\" = '$swt/run|$swt/run/keyring/ssh|2|openbox session|b|' ]"
rm -f "$swt/home/.xsession-errors"; ln -s /dev/null "$swt/home/.xsession-errors"
check "login: after making room the session's log stays off" "[ \"\$(swr $swt/home)\" = '||2|openbox session|b|' ] && [ -f $swt/home/.xsession-errors ] && [ ! -L $swt/home/.xsession-errors ]"
rm -rf "${swt:?}"
# Login/lock screen: the automatic value (greeter-screen), at 200 % GTK twice as big (greeter-wrapper)
printf '#!/bin/sh\necho "$HS_P"\n' > "$HS/bin/rec"; chmod 0755 "$HS/bin/rec"
gsx() { HS_P=$1 SIMPLEOS_SCALE=$HS/bin/rec SIMPLEOS_GREETER_CONFD=$HS/gconf SIMPLEOS_LOCALE_FILE=/nonexistent \
       SIMPLEOS_DATE_FORMATS=/bin/true /usr/local/lib/simpleos/greeter-screen; }
check "login screen: text not bigger at 200 % or the file left at 100 % (greeter-screen)" \
      "gsx 200 && grep -qx 'xft-dpi=192' $HS/gconf/50-simpleos-scale.conf && grep -qx 'cursor-theme-size=48' $HS/gconf/50-simpleos-scale.conf &&
       gsx 100 && [ ! -e $HS/gconf/50-simpleos-scale.conf ] && [ -e $HS/gconf/50-simpleos-clock.conf ]"
GW=/usr/local/lib/simpleos/greeter-wrapper
check "login screen: greeter-wrapper not used, does not start the greeter, or GTK not twice as big at 200 %" \
      "grep -qx 'greeter-wrapper=$GW' /etc/lightdm/lightdm.conf.d/10_simpleos.conf &&
       [ \"\$(SIMPLEOS_GREETER_SCALE_CONF=$HS/nonexistent $GW sh -c 'echo \${GDK_SCALE:-none}')\" = none ] &&
       printf '[greeter]\nxft-dpi=192\n' > $HS/gw.conf && [ \"\$(SIMPLEOS_GREETER_SCALE_CONF=$HS/gw.conf $GW sh -c 'echo \$GDK_SCALE \$GDK_DPI_SCALE')\" = '2 0.5' ] &&
       printf '[greeter]\nxft-dpi=144\n' > $HS/gw.conf && [ \"\$(SIMPLEOS_GREETER_SCALE_CONF=$HS/gw.conf $GW sh -c 'echo \${GDK_SCALE:-none}')\" = none ]"
# GTK (xsettingsd) and Openbox (theme copy: borders and paddings) follow the scale
mkdir -p "$HS/th/.cache/simpleos"
thx() { printf 'percent=%s\n' "$1" > "$HS/th/.cache/simpleos/scale"; shift; env -u DISPLAY HOME="$HS/th" /usr/local/bin/simpleos-theme "$@" >/dev/null 2>&1; }
check "simpleos-theme: XSETTINGS without the display scale (GTK would stay small at 200 %)" \
      "thx 200 --xsettings && grep -qx 'Gdk/WindowScalingFactor 2' $HS/th/.config/xsettingsd/xsettingsd.conf &&
       grep -qx 'Net/ThemeName \"Arc-Dark\"' $HS/th/.config/xsettingsd/xsettingsd.conf"
check "simpleos-theme: Openbox paddings not scaled at 150 % or a theme copy left at 100 % with the default accent" \
      "thx 150 --openbox-theme && grep -qx 'menu.border.width: 9' $HS/th/.themes/SimpleOS/openbox-3/themerc &&
       grep -qx 'padding.width: 12' $HS/th/.themes/SimpleOS/openbox-3/themerc && grep -qx 'window.active.border.color: #fab387' $HS/th/.themes/SimpleOS/openbox-3/themerc &&
       thx 100 --openbox-theme && [ ! -e $HS/th/.themes/SimpleOS ]"
# #121: window buttons – own images (10 px at 100 % instead of Openbox's built-in 6 px), one set per scale (Openbox does
# not scale them), a bigger button through the label's invisible bevel, red close on hover; the user's theme copy takes
# the set of its scale (a copy without images fell back to the 6 px bitmaps)
xw() { sed -n 's/^#define [a-z_]*_width //p' "$1" 2>/dev/null; }
OBT=/usr/share/themes/SimpleOS/openbox-3
OBC=$HS/th/.themes/SimpleOS/openbox-3
check "window buttons: the theme has no images of its own, or a set has the wrong size (#121)" \
      "bok=1; for n in iconify max max_toggled close; do [ \"\$(xw $OBT/\$n.xbm)\" = 10 ] || bok=0;
         for pw in 125:12 150:15 200:20; do [ \"\$(xw /usr/share/simpleos/openbox-buttons/\${pw%%:*}/\$n.xbm)\" = \${pw#*:} ] || bok=0; done; done; [ \$bok = 1 ]"
check "window buttons: no bigger click area (label bevel) or no red close button on hover (#121)" \
      "lok=1; for w in active inactive; do grep -qx \"window.\$w.label.bg: raised solid bevel2\" $OBT/themerc &&
         grep -qx \"window.\$w.label.bg.highlight: 0\" $OBT/themerc && grep -qx \"window.\$w.label.bg.shadow: 0\" $OBT/themerc &&
         grep -qx \"window.\$w.button.close.hover.bg.color: #d20f39\" $OBT/themerc || lok=0; done; [ \$lok = 1 ]"
mkdir -p "$HS/th/.config/simpleos"
check "simpleos-theme: the Openbox theme copy lacks the button images of its scale (#121)" \
      "thx 150 --openbox-theme && [ \"\$(xw $OBC/close.xbm)\" = 15 ] && [ \"\$(xw $OBC/max_toggled.xbm)\" = 15 ] &&
       thx 200 --openbox-theme && [ \"\$(xw $OBC/close.xbm)\" = 20 ] && [ \"\$(xw $OBC/iconify.xbm)\" = 20 ] &&
       printf 'mode=dark\naccent=mauve\n' > $HS/th/.config/simpleos/theme && thx 100 --openbox-theme &&
       [ \"\$(xw $OBC/close.xbm)\" = 10 ] && [ \"\$(xw $OBC/max.xbm)\" = 10 ]"
rm -f "$HS/th/.config/simpleos/theme"; thx 100 --openbox-theme
# 1.1.2: user migration 140 – the hover highlight and the softened accent selection for accounts whose config.rasi was
# not merged (theme colors in the same places): built from the current skel file the way 1.1.1 shipped it, peach accent
M140=/usr/share/simpleos/edition/migrations/user/140-menu-highlight
mkdir -p "$wt/m140/.config/rofi"
sed -e '/hover-select: true;/d' -e '/^    sort: true;/d' -e '/sorting-method: "fzf";/d' -e '/^ *sel: *#/d' \
    -e 's/background-color: @sel;/background-color: @bg-alt;/' -e 's/border:           0px 0px 0px 4px;/border:           0px 0px 0px 3px;/' \
    /etc/skel/.config/rofi/config.rasi > "$wt/m140/.config/rofi/config.rasi"
check "user migration 140: old config.rasi does not get hover/sort/softened accent selection (dark, peach)" \
      "[ -x $M140 ] && HOME=$wt/m140 $M140 && R=$wt/m140/.config/rofi/config.rasi &&
       awk '/^configuration \\{/,/^\\}/' \$R | grep -qx '    hover-select: true;' &&
       awk '/^configuration \\{/,/^\\}/' \$R | grep -qx '    sorting-method: \"fzf\";' &&
       [ \$(grep -cE '^ *sel: *#fab38759;' \$R) -eq 1 ] && awk '/^element selected.normal/,/^\\}/' \$R | grep -qE '^ *background-color: *@sel;' &&
       awk '/^element selected.normal/,/^\\}/' \$R | grep -q '0px 0px 0px 4px'"
cp /etc/skel/.config/rofi/config.rasi "$wt/m140/.config/rofi/config.rasi"
sed -i -e 's/^\( *accent: *\)#fab387;/\1#fe640b;/' -e 's/^\( *sel: *\)#[0-9a-f]*;/\1#89b4fa59;/' -e 's/^\( *bg: *\)#1e1e2e;/\1#eff1f5;/' "$wt/m140/.config/rofi/config.rasi"
check "user migration 140: merged config.rasi keeps the shipped blue selection instead of the account's accent (light)" \
      "HOME=$wt/m140 $M140 && HOME=$wt/m140 $M140 && R=$wt/m140/.config/rofi/config.rasi &&
       [ \$(grep -cE '^ *sel: *#fe640b40;' \$R) -eq 1 ] && [ \$(grep -c 'hover-select' \$R) -eq 1 ]"
rm -rf "$wt/m140"
check "user migration 130 (window buttons in the theme copy, #121) missing" \
      "[ -x /usr/share/simpleos/edition/migrations/user/130-window-buttons ] &&
       grep -q 'simpleos-theme --openbox-theme' /usr/share/simpleos/edition/migrations/user/130-window-buttons"
check "Xsession: display scale not set before the desktop starts (82simpleos-scale)" \
      "sh -n /etc/X11/Xsession.d/82simpleos-scale && grep -q 'simpleos-scale --session' /etc/X11/Xsession.d/82simpleos-scale &&
       grep -q 'simpleos-display --restore' /etc/X11/Xsession.d/82simpleos-scale"
check "simpleos-display: a resolution change does not keep the taskbar at the display scale (simpleos-scale --refresh)" \
      "[ \"\$(grep -c 'scale_refresh\|screens_changed' /usr/local/bin/simpleos-display)\" -ge 7 ]"
rm -rf "${HS:?}"
# Control Center → Wi-Fi (#76): its own view – the list online AND offline, Disconnect on the connected network,
# no Setup Wizard texts ("Next"); the nmcli dummy of simpleos-wifi above
check "Control Center → Wi-Fi: online via Wi-Fi -> no list / no Disconnect (#76)" "ccpy NET=wifi python3 -c \"$CCL
w = c.network; s = w.network_state(); v = c.wifi_view(s, w.wifi_networks(s['wifi']))
assert v['status'] == 'Connected to Home' and [r[0] for r in v['rows']] == ['Home', 'Office', 'Cafe'], v
assert v['rows'][0][1:] == ('Connected', True, True, 'Disconnect') and v['rows'][1][4] == v['rows'][2][4] == 'Connect', v
assert v['rows'][2][1] == 'Weak signal · open' and 'switch' in v['hint'] and 'Next' not in str(v), v
assert not any(x in str(v) for x in ('wlan0', 'eth0')), v
assert c.disconnect_wifi(w.nmcli, s['wifi']) == (True, 'Disconnected.')\" && grep -qx 'nmcli device disconnect wlan0' $S/calls"
check "Control Center → Wi-Fi: offline -> no list (#76)" "ccpy NET=wifi-down python3 -c \"$CCL
w = c.network; s = w.network_state(); v = c.wifi_view(s, w.wifi_networks(s['wifi']))
assert v['status'] == 'Not connected' and [r[4] for r in v['rows']] == ['Connect'] * 3 and v['hint'].startswith('Click Connect'), v\""
check "Control Center → Wi-Fi: online via cable -> no Wi-Fi list (#76)" "ccpy NET=wifi-eth python3 -c \"$CCL
w = c.network; s = w.network_state(); v = c.wifi_view(s, w.wifi_networks(s['wifi']))
assert 'network cable' in v['status'] and len(v['rows']) == 3, v\""
check "Control Center → Wi-Fi: Wi-Fi off / no Wi-Fi / nothing found wrong (#76)" "ccpy NET=wifi-off python3 -c \"$CCL
w = c.network; s = w.network_state(); v = c.wifi_view(s, [('Home', 80, True, False)])
assert not v['rows'] and 'turned off' in v['hint'] and 'switch' in v['hint'], v
v = c.wifi_view({'wifi': None, 'radio': True, 'kind': 'ethernet', 'name': 'Wired connection 1'}, [])
assert v['hint'] == 'This computer has no Wi-Fi.' and not v['rows'], v
v = c.wifi_view({'wifi': 'wlan0', 'radio': True, 'kind': None, 'name': ''}, [])
assert 'No Wi-Fi networks found' in v['hint'] and 'Refresh' in v['hint'], v\""
# #243: a band the network does not work with is put back (the profile kept it for good: offline, chooser gone);
# "id NAME" in every call (a profile called "id" was read as the keyword)
check "Control Center → Wi-Fi band: a failed reconnect keeps the new band, or a profile name taken as a keyword (#243)" \
      "python3 -c \"$CCL
from types import SimpleNamespace as N
def fake(up_ok):
    calls = []
    def nmcli(*a, **_k):
        calls.append(' '.join(a))
        rc = 0 if 'up' not in a or up_ok.pop(0) else 4
        return N(returncode=rc, stdout='bg\\n' if a[0] == '-g' else '')
    return nmcli, calls
n, calls = fake([False, True])
assert c.change_band(n, 'id', 'a') == 'restored', calls
assert calls == ['-g 802-11-wireless.band connection show id id', 'connection modify id id 802-11-wireless.band a',
                 '--wait 30 connection up id id', 'connection modify id id 802-11-wireless.band bg', '--wait 30 connection up id id'], calls
n, calls = fake([True])
assert c.change_band(n, 'Home', 'auto') == 'ok' and calls[1] == 'connection modify id Home 802-11-wireless.band ' and len(calls) == 3, calls\""
# (#76: the Wi-Fi page keeps the other networks while connected – part 45 looks at the page, NET=wifi)
# ---- Control Center → Apps (1.0.5): default apps (mimeapps.list) and startup apps (XDG autostart)
ap=$wt/apps
rm -rf "$ap"; mkdir -p "$ap/share/applications" "$ap/xdg/autostart" "$wt/home/.config/autostart"
desk() {  # id name mimetypes [extra line]
    printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\nMimeType=%s\n%s\n' "$2" "${1%.desktop}" "$3" "${4:-}" > "$ap/share/applications/$1"
}
desk firefox-esr.desktop "Firefox ESR" "text/html;application/xhtml+xml;x-scheme-handler/http;x-scheme-handler/https;" "Categories=Network;WebBrowser;"
desk chromium.desktop "Chromium" "text/html;application/xhtml+xml;x-scheme-handler/http;x-scheme-handler/https;application/pdf;" "Categories=Network;WebBrowser;"
desk atril.desktop "Atril Document Viewer" "application/pdf;application/postscript;"
desk viewnior.desktop "Viewnior" "image/png;image/jpeg;"
desk feh.desktop "feh" "image/jpeg;image/webp;" "NoDisplay=true"
desk gthumb.desktop "gThumb" "image/jpeg;image/png;image/webp;"
desk mousepad.desktop "Mousepad" "text/plain;"
desk hidden.desktop "Hidden" "text/plain;" "Hidden=true"
desk tryexec.desktop "Missing" "text/plain;" "TryExec=/nonexistent/simpleos-test"
# office suites (#75): LibreOffice in three apps, ONLYOFFICE in one (fewer types than LibreOffice)
OX=application/vnd.openxmlformats-officedocument
desk libreoffice-writer.desktop "LibreOffice Writer" "application/vnd.oasis.opendocument.text;$OX.wordprocessingml.document;application/msword;application/rtf;text/rtf;"
desk libreoffice-calc.desktop "LibreOffice Calc" "application/vnd.oasis.opendocument.spreadsheet;$OX.spreadsheetml.sheet;application/vnd.ms-excel;text/csv;"
desk libreoffice-impress.desktop "LibreOffice Impress" "application/vnd.oasis.opendocument.presentation;$OX.presentationml.presentation;application/vnd.ms-powerpoint;"
desk org.onlyoffice.desktopeditors.desktop "ONLYOFFICE" "application/vnd.oasis.opendocument.text;$OX.wordprocessingml.document;$OX.spreadsheetml.sheet;$OX.presentationml.presentation;text/csv;"
# a browser without the https scheme in MimeType still counts (it takes a link: %u); a helper in the same category not
printf '[Desktop Entry]\nType=Application\nName=NetSurf\nExec=netsurf %%u\nCategories=Network;WebBrowser;\n' > "$ap/share/applications/netsurf.desktop"
printf '[Desktop Entry]\nType=Application\nName=Tor Browser Launcher Settings\nExec=torbrowser-launcher --settings\nCategories=Network;WebBrowser;\n' > "$ap/share/applications/tor-settings.desktop"
printf '[Default Applications]\ntext/html=firefox-esr.desktop\napplication/xhtml+xml=firefox-esr.desktop\nx-scheme-handler/http=firefox-esr.desktop\nx-scheme-handler/https=firefox-esr.desktop\napplication/pdf=atril.desktop\napplication/postscript=atril.desktop\nimage/png=viewnior.desktop\nimage/jpeg=viewnior.desktop\nimage/webp=feh.desktop\ntext/plain=mousepad.desktop\n' > "$ap/mimeapps.list"
printf '[Desktop Entry]\nType=Application\nName=Print Queue Applet\nExec=system-config-printer-applet\n' > "$ap/xdg/autostart/print-applet.desktop"
printf '[Desktop Entry]\nType=Application\nName=GNOME only\nExec=true\nOnlyShowIn=GNOME;\n' > "$ap/xdg/autostart/gnome-only.desktop"
printf '[Desktop Entry]\nType=Application\nName=nm-applet\nExec=nm-applet\n' > "$ap/xdg/autostart/nm-applet.desktop"
printf '[Desktop Entry]\nType=Application\nName=Discord\nExec=discord\nX-GNOME-Autostart-enabled=true\n' > "$wt/home/.config/autostart/discord.desktop"
printf '[Added Associations]\nfoo/bar=x.desktop;\n' > "$wt/home/.config/mimeapps.list"
# the apps' names in the session's language (before: "Atril Document Viewer" in a German window)
mkdir -p "$ap/de/applications" "$ap/xde/autostart"
printf '[Desktop Entry]\nType=Application\nName=Document Viewer\nName[de]=Dokumentenbetrachter\nExec=atril %%U\nMimeType=application/pdf;\n' > "$ap/de/applications/atril.desktop"
printf '[Desktop Entry]\nType=Application\nName=Print Queue Applet\nName[de]=Druckwarteschlange\nComment=Jobs\nComment[de]=Aufträge\nExec=true\n' > "$ap/xde/autostart/print-applet.desktop"
check "Control Center → Apps: app names not in the session's language" "ccpy LANG=de_DE.UTF-8 XDG_DATA_DIRS=$ap/de XDG_CONFIG_DIRS=$ap/xde python3 -c \"$CCL
apps = c.installed_apps(); g = {x[0]: x for x in c.DEFAULT_APPS}
assert ('atril.desktop', 'Dokumentenbetrachter') in c.candidates(g['pdf'], apps), c.candidates(g['pdf'], apps)
assert [x[1:3] for x in c.startup_apps() if x[0] == 'print-applet.desktop'] == [('Druckwarteschlange', 'Aufträge')], c.startup_apps()\""
check "Control Center → Apps: default apps / startup apps wrong" "ccpy XDG_DATA_DIRS=$ap/share XDG_CONFIG_DIRS=$ap/xdg SIMPLEOS_SYSTEM_MIMEAPPS=$ap/mimeapps.list python3 -c \"$CCL
apps = c.installed_apps()
assert 'hidden.desktop' not in apps and 'tryexec.desktop' not in apps and 'feh.desktop' in apps, sorted(apps)
g = {x[0]: x for x in c.DEFAULT_APPS}
assert [i for i, _n in c.candidates(g['image'], apps)] == ['gthumb.desktop', 'viewnior.desktop'], c.candidates(g['image'], apps)
assert [i for i, _n in c.candidates(g['browser'], apps)] == ['chromium.desktop', 'firefox-esr.desktop', 'netsurf.desktop'], c.candidates(g['browser'], apps)
assert not c.candidates(g['mail'], apps)
assert c.current_default('image/jpeg', apps) == 'viewnior.desktop'
assert c.family(g['image'], 'gthumb.desktop', apps) == ['image/jpeg', 'image/png', 'image/webp'], c.family(g['image'], 'gthumb.desktop', apps)
assert c.family(g['pdf'], 'chromium.desktop', apps) == ['application/pdf']
assert c.set_default(g['image'], 'gthumb.desktop', apps) and c.set_default(g['browser'], 'chromium.desktop', apps)
assert c.current_default('image/webp', apps) == 'gthumb.desktop' and c.current_default('x-scheme-handler/http', apps) == 'chromium.desktop'
assert c.current_default('application/pdf', apps) == 'atril.desktop'
m = open('$wt/home/.config/mimeapps.list').read()
assert 'foo/bar=x.desktop;' in m and 'image/webp=gthumb.desktop;' in m and m.count('[Default Applications]') == 1, m
assert 'x-scheme-handler/https=chromium.desktop;' in m and 'text/html=chromium.desktop;' in m, m
import os; old = '$wt/home/.local/share/applications/defaults.list'; assert not os.path.exists(old), 'defaults.list written'
os.makedirs(os.path.dirname(old), exist_ok=True); open(old, 'w').write('[Default Applications]\\napplication/pdf=chromium.desktop\\n')
assert c.current_default('application/pdf', apps) == 'atril.desktop', 'shows an app of defaults.list that nothing opens'; os.remove(old)
assert c.set_default(g['image'], 'viewnior.desktop', apps) and c.current_default('image/png', apps) == 'viewnior.desktop'
assert c.read_defaults('$wt/home/.config/mimeapps.list')['image/webp'] == 'gthumb.desktop'
oo, wr = 'org.onlyoffice.desktopeditors.desktop', 'libreoffice-writer.desktop'
for k, lo in (('documents', wr), ('spreadsheets', 'libreoffice-calc.desktop'), ('presentations', 'libreoffice-impress.desktop')):
    assert [i for i, _n in c.candidates(g[k], apps)] == [lo, oo], (k, c.candidates(g[k], apps))
    assert c.current_default(g[k][3], apps) == '', k
assert c.family(g['documents'], wr, apps) == sorted(['application/msword', 'application/rtf', 'application/vnd.oasis.opendocument.text', '$OX.wordprocessingml.document', 'text/rtf']), c.family(g['documents'], wr, apps)
assert c.family(g['spreadsheets'], oo, apps) == ['$OX.spreadsheetml.sheet', 'text/csv'], c.family(g['spreadsheets'], oo, apps)
assert c.set_default(g['documents'], oo, apps) and c.current_default('$OX.wordprocessingml.document', apps) == oo
assert c.current_default('application/vnd.oasis.opendocument.text', apps) == oo and c.current_default('application/msword', apps) == ''
assert c.set_default(g['spreadsheets'], oo, apps) and c.set_default(g['documents'], wr, apps)
assert c.current_default('$OX.wordprocessingml.document', apps) == wr and c.current_default('application/msword', apps) == wr
assert c.current_default('$OX.spreadsheetml.sheet', apps) == oo and c.current_default('text/csv', apps) == oo
assert c.current_default('$OX.presentationml.presentation', apps) == ''
st = {x[0]: x for x in c.startup_apps()}
assert sorted(st) == ['discord.desktop', 'print-applet.desktop'], sorted(st)
assert st['discord.desktop'][3] and st['discord.desktop'][4] and st['print-applet.desktop'][3] and not st['print-applet.desktop'][4]
assert c.set_startup('print-applet.desktop', False)
assert not {x[0]: x for x in c.startup_apps()}['print-applet.desktop'][3]
assert 'Hidden=true' in open('$wt/home/.config/autostart/print-applet.desktop').read()
assert c.set_startup('print-applet.desktop', True) and not __import__('os').path.exists('$wt/home/.config/autostart/print-applet.desktop')
assert c.set_startup('discord.desktop', False)
t = open('$wt/home/.config/autostart/discord.desktop').read()
assert 'Hidden=true' in t and 'Exec=discord' in t, t
assert not {x[0]: x for x in c.startup_apps()}['discord.desktop'][3]
assert c.set_startup('discord.desktop', True) and {x[0]: x for x in c.startup_apps()}['discord.desktop'][3]
assert c.add_startup('mousepad.desktop', apps) and 'mousepad.desktop' in {x[0] for x in c.startup_apps()}
assert c.autostart_exec('mousepad %U') == 'mousepad' and c.autostart_exec('steam %u -silent') == 'steam -silent'
fp = '/usr/bin/flatpak run --branch=stable --arch=x86_64 --command=discord com.discordapp.Discord @@u %U @@'
assert c.autostart_exec(fp) == fp.replace(' @@u %U @@', ''), c.autostart_exec(fp)
assert c.autostart_exec('notify-send 100%%') == 'notify-send 100%'
assert c.remove_startup('discord.desktop') and 'discord.desktop' not in {x[0] for x in c.startup_apps()}
keys = [k for k, _t, _i in c.PAGES]
assert len(set(keys)) == len(keys) and all(v in keys for v in c.ALIASES.values()) and c.GROUP_STARTS <= set(keys)
\""
rm -rf "$ap"
# (#175: '--search' of a second start reaches the open window – a Broadway check in part 45)
# #175: our own login helpers are not "startup apps" – switching one off broke it (SOS Bridge menu sync)
check "Control Center → Startup apps lists an internal Simple OS login helper (AUTOSTART_OWN, #175)" \
      "env XDG_CONFIG_HOME=$wt/home/.config-none XDG_CONFIG_DIRS=/etc/xdg python3 -c \"$CCL; import glob, os
own = {os.path.basename(f) for f in glob.glob('/etc/xdg/autostart/simpleos-*.desktop')}
shown = {a[0] for a in c.startup_apps()}
assert own and not own & shown, sorted(own & shown)\""
# #259: two GTK rules as a check of the code's structure (any module, wherever #200 moves the code) instead of greps
# for one line each – the background job of bg() reads no widget (#175), nothing reads a widget after destroy() (#150)
cat > "$wt/gtklint.py" <<'GTKLINT'
"""gtklint.py FILE…: two GTK rules – (1) no widget read (get_text, get_active …) in a background job: the work of bg(),
the target of a Thread, and what they call in the same file (GTK is not thread-safe, #175). A job this cannot find is
reported too (#273). (2) no widget read after .destroy() in the same function (a destroyed Gtk.Entry returns "",
#150/#242)."""
import ast, sys
READS = {"get_text", "get_active", "get_value", "get_active_id", "get_active_text", "get_buffer"}
FUNC = (ast.FunctionDef, ast.AsyncFunctionDef)
NO_GUI = {"wait"}          # Popen.wait: a program, no widget
trees = {path: ast.parse(open(path).read(), path) for path in sys.argv[1:]}
defs = {path: {} for path in trees}
for path, tree in trees.items():
    for node in ast.walk(tree):
        for child in ast.iter_child_nodes(node):
            child.up = node
        if isinstance(node, FUNC):
            defs[path].setdefault(node.name, []).append(node)
bad, jobs = [], 0

def reads(node):
    return [n for n in ast.walk(node) if isinstance(n, ast.Call) and isinstance(n.func, ast.Attribute) and n.func.attr in READS]

def name_of(f):
    return getattr(f, "id", getattr(f, "attr", ""))

def param_of(node, name):      # the function around node that has a parameter of this name (and defines nothing else by it)
    while node := getattr(node, "up", None):
        if isinstance(node, (*FUNC, ast.Lambda)) and name in [a.arg for a in node.args.args + node.args.kwonlyargs]:
            return node

def bodies(work, path):        # the code a job runs; None = not found
    if isinstance(work, ast.Lambda):
        return [work.body]     # its default arguments run when it is made (GTK's thread): only the body
    if isinstance(work, ast.Attribute) and getattr(work.value, "id", "") != "self":
        found = [f for d in defs.values() for f in d.get(work.attr, [])]       # c.NAME: the logic, any file
        return found or ([] if work.attr in NO_GUI else None)
    return defs[path].get(name_of(work)) or None

def scan(work, path, where):
    todo, seen = bodies(work, path), set()
    if todo is None:
        bad.append(f"{path}:{where}: background job not found ({ast.unparse(work)})")
        return
    todo = list(todo)
    while todo:
        b = todo.pop()
        if id(b) in seen:
            continue
        seen.add(id(b))
        for r in reads(b):
            bad.append(f"{path}:{r.lineno}: widget read in a background job ({r.func.attr})")
        for n in ast.walk(b):   # what it calls itself (not what it hands to GLib.idle_add)
            if isinstance(n, ast.Call) and (isinstance(n.func, ast.Name) or getattr(getattr(n.func, "value", None), "id", "") == "self"):
                todo += defs[path].get(name_of(n.func), [])

wrappers = {"bg": 0}           # functions that run an argument of theirs in the background: name -> its position
calls = [(p, n) for p, t in trees.items() for n in ast.walk(t) if isinstance(n, ast.Call)]
done = set()
while todo_names := set(wrappers) - done:
    for path, node in calls:
        name = name_of(node.func)
        if name in todo_names and len(node.args) > wrappers[name]:
            work = node.args[wrappers[name]]
        elif name == "Thread" and "Thread" not in done and any(k.arg == "target" for k in node.keywords):
            work = next(k.value for k in node.keywords if k.arg == "target")
        else:
            continue
        jobs += 1
        f = param_of(node, work.id) if isinstance(work, ast.Name) and work.id not in defs[path] else None
        if isinstance(f, FUNC):
            names = [a.arg for a in f.args.args]
            wrappers.setdefault(f.name, names.index(work.id) - (names[0] == "self"))
        else:
            scan(work, path, node.lineno)
    done |= todo_names | {"Thread"}
for path, tree in trees.items():
    for node in ast.walk(tree):
        if isinstance(node, FUNC):
            destroyed = [n.lineno for n in ast.walk(node) if isinstance(n, ast.Call) and isinstance(n.func, ast.Attribute)
                         and n.func.attr == "destroy" and isinstance(n.func.value, ast.Name)]
            if destroyed:
                first = min(destroyed)
                inner = {id(x) for f in ast.walk(node) if f is not node and isinstance(f, (*FUNC, ast.Lambda)) for x in ast.walk(f)}
                for r in reads(node):
                    if r.lineno > first and id(r) not in inner:
                        bad.append(f"{path}:{r.lineno}: widget read after destroy() (line {first})")
print("\n".join(sorted(set(bad))))
print(f"jobs: {jobs}, wrappers: {' '.join(sorted(wrappers))}", file=sys.stderr)
sys.exit(1 if bad else 0)
GTKLINT
GTKSRC="/usr/local/bin/simpleos-control-center /usr/local/bin/simpleos-software-center /usr/local/bin/simpleos-windows-app /usr/local/sbin/simpleos-installer-restart $(echo /usr/local/lib/simpleos/python/simpleos/*.py /usr/local/lib/simpleos/python/simpleos/cc/logic/*.py /usr/local/lib/simpleos/python/simpleos/wizard/*.py) $CCUI"
python3 "$wt/gtklint.py" $GTKSRC > "$wt/gtklint.out" 2>"$wt/gtklint.err"
check "a background job reads a widget, or a job this check cannot find (GTK is not thread-safe, #175, #273: $(grep -v 'after destroy' "$wt/gtklint.out" | head -n 3 | tr '\n' ' '))" \
      "grep -qE '^jobs: [4-9][0-9], wrappers: bg load_then$' $wt/gtklint.err && ! grep -v 'after destroy' $wt/gtklint.out | grep ."
check "Control Center → Users: password read after the dialog is destroyed (new accounts get no password, #150)" \
      "[ -s $wt/gtklint.err ] && ! grep -q 'after destroy' $wt/gtklint.out"
# the check itself: a widget read in a Thread, in a function the job calls, and a job from nowhere
printf 'import threading\ndef bg(work, done): pass\nclass W:\n    def go(self):\n        threading.Thread(target=self.work).start()\n        bg(self.w.elsewhere, None)\n    def work(self):\n        self.more()\n    def more(self):\n        self.e.get_text()\n' > "$wt/lintbad.py"
check "the check for background jobs misses a Thread, a called function or an unknown job (#273)" \
      "! python3 $wt/gtklint.py $wt/lintbad.py > $wt/lintbad.out 2>/dev/null && [ \$(grep -c . $wt/lintbad.out) = 2 ] &&
       grep -q ':10: widget read in a background job' $wt/lintbad.out && grep -q ':6: background job not found (self.w.elsewhere)' $wt/lintbad.out"
# #268: the logic module is "c" in every page – a function that uses the name for something else (a combo box, a bool)
# and then calls c.LOGIC gets an AttributeError that a background job swallows. The same for "_" (the translation).
cat > "$wt/shadow.py" <<'SHADOW'
import ast, sys
F = (ast.FunctionDef, ast.AsyncFunctionDef, ast.Lambda)
def own(f):      # the nodes of a function without the functions inside it
    todo = list(f.body) if isinstance(f.body, list) else [f.body]
    while todo:
        n = todo.pop()
        yield n
        if not isinstance(n, F):
            todo.extend(ast.iter_child_nodes(n))
def shadowed(tree, logic):
    for f in (n for n in ast.walk(tree) if isinstance(n, F)):
        a = f.args
        names = {x.arg for x in a.posonlyargs + a.args + a.kwonlyargs + [v for v in (a.vararg, a.kwarg) if v]}
        names |= {n.id for n in own(f) if isinstance(n, ast.Name) and isinstance(n.ctx, ast.Store)}
        names -= {g for n in own(f) if isinstance(n, ast.Global) for g in n.names}
        body = f.body if isinstance(f.body, list) else [f.body]
        for n in (x for b in body for x in ast.walk(b)):
            if "c" in names and isinstance(n, ast.Attribute) and isinstance(n.value, ast.Name) and n.value.id == "c" and n.attr in logic:
                yield n.lineno, "c." + n.attr
            if "_" in names and isinstance(n, ast.Call) and isinstance(n.func, ast.Name) and n.func.id == "_":
                yield n.lineno, "_()"
SHADOW
check "Control Center: a page uses the name of the logic module (c) or of the translation (_) for something else and then calls it (#268)" \
      "python3 -B -c \"$CCL; exec(open('$wt/shadow.py').read())
assert list(shadowed(ast.parse('def f(c):\n    return lambda: c.volume()'), {'volume'})), 'the rule itself finds nothing'
bad = {(p, *hit) for p in sys.argv[1:] for hit in shadowed(ast.parse(open(p).read()), set(vars(c)))}
assert len(sys.argv) > 5 and not bad, bad\" $CCUI"
# #234: passwd's questions answered by their text – an account without a password gets no "Current password:"
# (PWD_MODE=empty); PWD_MODE=weak: PAM refuses the new password and asks again
pwm=$(mktemp -d)
cat > "$pwm/passwd" <<'PWM'
#!/bin/sh
stty -echo 2>/dev/null
echo "Changing password for me."
if [ "$PWD_MODE" != empty ]; then printf 'Current password: '; read -r a; [ "$a" = old1 ] || { echo "passwd: Authentication token manipulation error"; exit 10; }; fi
printf 'New password: '; read -r b
printf 'Retype new password: '; read -r c
if [ "$PWD_MODE" = weak ]; then echo "BAD PASSWORD: it is too short"; printf 'New password: '; read -r b; exit 10; fi
[ "$b" = new2 ] && [ "$c" = new2 ] || { echo "Sorry, passwords do not match."; exit 10; }
echo "passwd: password updated successfully"
PWM
chmod 0755 "$pwm/passwd"
check "Control Center: own password – account without a password, or the usual three questions (#234)" \
      "ccpy env PATH=$pwm:\$PATH PWD_MODE=empty python3 -c \"$CCL; assert c.change_own_password('', 'new2', 10) == (True, ''), 1
import os; os.environ['PWD_MODE'] = 'normal'; assert c.change_own_password('old1', 'new2', 10) == (True, ''), 2
r = c.change_own_password('wrong', 'new2', 10); assert not r[0] and 'current password is wrong' in r[1], r\""
check "Control Center: own password – PAM asks again for a too short one, the window waits for the timeout" \
      "ccpy env PATH=$pwm:\$PATH PWD_MODE=weak python3 -c \"$CCL
import time; t = time.monotonic(); r = c.change_own_password('old1', 'new2', 20); assert not r[0] and 'too short' in r[1] and time.monotonic() - t < 10, r\""
rm -rf "$pwm"
# #75: two apps for a type and nothing chosen (LibreOffice + ONLYOFFICE) -> "Choose an app…" instead of an empty field
printf 'VERSION_ID="9.9.9"\n' > "$wt/osr"
check "Control Center: Simple OS version not read" "ccpy SIMPLEOS_OS_RELEASE=$wt/osr python3 -c \"$CCL; assert c.os_version() == '9.9.9'\""
# Callers that open a page by name: every name must be a page or an alias (otherwise the window opens on Wi-Fi)
cc_callers=$(grep -rhoE 'simpleos-control-center [a-z-]+' /etc/skel /usr/local/bin /usr/local/sbin /usr/share/applications 2>/dev/null |
             awk '{print $2}' | sort -u)
check "Control Center: no caller that opens a page by name found (#251: the loop below would check nothing)" "[ -n \"\$cc_callers\" ]"
for pg in $cc_callers; do
    check "simpleos-control-center $pg: no such page" "python3 -c \"$CCL; assert '$pg' in [k for k, _t, _i in c.PAGES] or '$pg' in c.ALIASES\""
done

