# ---- 1.0.4: power button, idle lock, screen blanking defaults, Wi-Fi country, git
for home in /etc/skel /home/simple; do
    rc=$home/.config/openbox/rc.xml; auto=$home/.config/openbox/autostart
    check "rc.xml: XF86PowerOff does not open the power menu in $home" \
          "grep -A1 'keybind key=\"XF86PowerOff\"' '$rc' | grep -qF '<command>/usr/local/bin/simpleos-powermenu</command>'"
    check "autostart: the power button inhibitor (logind) missing in $home" \
          "grep -q '^systemd-inhibit --what=handle-power-key ' '$auto'"
    check "autostart: the power button inhibitor outlives the session (blocks the button at the login screen) in $home" \
          "grep -A1 '^systemd-inhibit --what=handle-power-key ' '$auto' | grep -qF -- '--mode=block xprop -root -spy ' &&
           ! grep -q 'sleep infinity' '$auto'"
    check "autostart: D-Bus activation environment (DISPLAY for simpleos-screensaver) missing in $home" \
          "grep -qx 'dbus-update-activation-environment --systemd DISPLAY XAUTHORITY 2>/dev/null' '$auto'"
done
check "xfce4-power-manager: screen-off defaults (10 minutes, DPMS on) or 'lock before sleep' off missing" \
      "python3 -c 'import sys, xml.etree.ElementTree as E; r = E.parse(sys.argv[1]).getroot()
want = {\"dpms-enabled\": \"true\", \"lock-screen-suspend-hibernate\": \"false\"}
for k in (\"blank-on-ac\", \"blank-on-battery\", \"dpms-on-ac-sleep\", \"dpms-on-ac-off\", \"dpms-on-battery-sleep\", \"dpms-on-battery-off\"):
    want[k] = \"10\"
for k, v in want.items():
    p = r.find(\"./property[@name=\x27xfce4-power-manager\x27]/property[@name=\x27%s\x27]\" % k); assert p is not None and p.get(\"value\") == v, k' $XFPM"
GS=/usr/local/lib/simpleos/greeter-screen
check "LightDM: the lock screen is not turned off (display-setup-script missing)" \
      "grep -qx 'display-setup-script=$GS' /etc/lightdm/lightdm.conf.d/10_simpleos.conf && sh -n $GS && grep -q 'xset s 120' $GS"
gk=$(mktemp -d)
check "greeter-screen: error exit stops the login" "env -i PATH=/nonexistent SIMPLEOS_GREETER_CONFD=$gk/confd /bin/sh $GS"
# #81: the login/lock screen's clock in the order of the system language. The greeter reads its main file last – a
# clock-format there would win over the generated one
printf '#!/bin/sh\ncase "$LC_TIME" in de_CH*) echo "short=%%a, %%-d. %%b" ;; *) echo "short=%%a, %%b %%-d" ;; esac\n' > "$gk/df"
chmod 0755 "$gk/df"
printf 'LANG=en_US.UTF-8\nLC_TIME="de_CH.UTF-8"\n' > "$gk/locale"
gsrun() { rm -rf "$gk/confd"; env -i SIMPLEOS_GREETER_CONFD="$gk/confd" SIMPLEOS_LOCALE_FILE="$1" SIMPLEOS_DATE_FORMATS="${2:-$gk/df}" /bin/sh $GS; }
check "greeter-screen: the login screen's clock not in the order of the system language (LC_TIME de_CH)" \
      "gsrun $gk/locale && grep -qx 'clock-format=%a, %-d. %b   %H:%M' $gk/confd/50-simpleos-clock.conf && grep -qx '\[greeter\]' $gk/confd/50-simpleos-clock.conf"
check "greeter-screen: without a system language / without the helper no clock (US form of before)" \
      "gsrun $gk/missing && grep -qx 'clock-format=%a, %b %-d   %H:%M' $gk/confd/50-simpleos-clock.conf &&
       gsrun $gk/locale $gk/missing && grep -qx 'clock-format=%a, %b %-d   %H:%M' $gk/confd/50-simpleos-clock.conf"
check "greeter-screen: the clock file is rewritten at every start although nothing changed" \
      "gsrun $gk/locale && touch -d '2020-01-01' $gk/confd/50-simpleos-clock.conf &&
       env -i SIMPLEOS_GREETER_CONFD=$gk/confd SIMPLEOS_LOCALE_FILE=$gk/locale SIMPLEOS_DATE_FORMATS=$gk/df /bin/sh $GS &&
       [ \$(stat -c %Y $gk/confd/50-simpleos-clock.conf) -lt 1600000000 ]"
check "LightDM: clock-format in lightdm-gtk-greeter.conf (read last, it beats the language order of greeter-screen)" \
      "! grep -q '^clock-format' /etc/lightdm/lightdm-gtk-greeter.conf && [ ! -e /etc/xdg/lightdm/lightdm-gtk-greeter.conf.d/50-simpleos-clock.conf ]"
# The keyboard layout of the login and lock screen: /etc/default/keyboard as it is now. X takes it from udev, which read
# the file when the keyboard was found, at the start of the computer – after a change in Control Center the lock screen
# (an X server of its own) took the password with the old layout until the next restart
printf '#!/bin/sh\nfor a; do printf "[%%s]" "$a"; done >> "%s/xkb"\nexit 1\n' "$gk" > "$gk/setxkbmap"; chmod 0755 "$gk/setxkbmap"
gkrun() { rm -f "$gk/xkb"; env -i SIMPLEOS_GREETER_CONFD="$gk/confd" SIMPLEOS_LOCALE_FILE="$gk/locale" SIMPLEOS_DATE_FORMATS="$gk/df" \
              SIMPLEOS_KEYBOARD_FILE="$gk/keyboard" SIMPLEOS_SETXKBMAP="$gk/setxkbmap" /bin/sh $GS; }
check "greeter-screen: the login screen does not take the layout of /etc/default/keyboard (or a failing setxkbmap stops it)" \
      "printf 'XKBMODEL=\"pc105\"\nXKBLAYOUT=\"us,ru\"\nXKBVARIANT=\",phonetic\"\nXKBOPTIONS=\"grp:alt_shift_toggle\"\n' > $gk/keyboard && gkrun &&
       [ \"\$(cat $gk/xkb)\" = '[-layout][us,ru][-variant][,phonetic][-model][pc105][-option][][-option][grp:alt_shift_toggle]' ]"
check "greeter-screen: layout without a variant and options" \
      "printf 'XKBLAYOUT=de\nXKBVARIANT=\"\"\n' > $gk/keyboard && gkrun && [ \"\$(cat $gk/xkb)\" = '[-layout][de][-variant][][-option][]' ]"
check "greeter-screen: Russian alone in the file (1.x wrote it so) – no password with Latin letters, locked out" \
      "printf 'XKBLAYOUT=\"ru\"\nXKBVARIANT=\"\"\nXKBOPTIONS=\"compose:menu\"\n' > $gk/keyboard && gkrun &&
       [ \"\$(cat $gk/xkb)\" = '[-layout][us,ru][-variant][,][-option][][-option][compose:menu,grp:alt_shift_toggle]' ]"
check "greeter-screen: sets a layout although the system has none" \
      "rm -f $gk/keyboard && gkrun && [ ! -e $gk/xkb ] && printf 'XKBLAYOUT=\"\"\n' > $gk/keyboard && gkrun && [ ! -e $gk/xkb ]"
rm -rf "${gk:?}"
# #206: one reader of /etc/default/locale – the last line wins (like pam_env), quotes go, LANGUAGE= is not LANG=; the
# shell (i18n.sh) and the Python tools (simpleos.syslocale) agree
lf=$(mktemp); printf 'LANG="de_DE.UTF-8"\nLANGUAGE=de\nLANG='"'"'fr_FR.UTF-8'"'"'\nLC_TIME=de_CH.UTF-8\n' > "$lf"
check "i18n.sh / simpleos.syslocale: /etc/default/locale read differently (#206)" \
      "[ \"\$(env -i sh -c '. /usr/local/lib/simpleos/i18n.sh; echo \"\$(sos_locale_var LANG $lf)|\$(SIMPLEOS_LOCALE_FILE=$lf sos_locale_var LC_TIME)|\$(sos_locale_var LC_PAPER $lf)\"')\" = 'fr_FR.UTF-8|de_CH.UTF-8|' ] &&
       env -i SIMPLEOS_LOCALE_FILE=$lf python3 -B -c \"import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python')
from simpleos.syslocale import value
assert (value('LANG'), value('LC_TIME', '$lf'), value('LC_PAPER')) == ('fr_FR.UTF-8', 'de_CH.UTF-8', ''), value('LANG')\" &&
       [ \"\$(env -i SIMPLEOS_LOCALE_FILE=$lf sh -c '. /usr/local/lib/simpleos/i18n.sh; echo \$SOS_LANG')\" = fr_FR.UTF-8 ]"
rm -f "$lf"
for pkg in git xss-lock; do
    check "package $pkg missing (package list)" "dpkg -s $pkg >/dev/null 2>&1"
done
# Wi-Fi regulatory country from the time zone
RD=/usr/local/sbin/simpleos-regdom
check "simpleos-regdom: missing/syntax error" "[ -x $RD ] && sh -n $RD"
check "simpleos-regdom: service/path/udev rule missing or not enabled" \
      "grep -qx 'ExecStart=$RD' /etc/systemd/system/simpleos-regdom.service &&
       grep -qx 'PathChanged=/etc/localtime' /etc/systemd/system/simpleos-regdom.path &&
       [ -L /etc/systemd/system/multi-user.target.wants/simpleos-regdom.service ] &&
       [ -L /etc/systemd/system/multi-user.target.wants/simpleos-regdom.path ] &&
       grep -q 'SUBSYSTEM==\"ieee80211\".*SYSTEMD_WANTS}+=\"simpleos-regdom.service\"' /etc/udev/rules.d/61-simpleos-regdom.rules"
# ($wt of the tests above is gone by now: own directory with the few tools the script needs)
rz=$(mktemp -d); mkdir -p "$rz/sys"
for t in sh awk head sed readlink env; do p=$(command -v "$t") && ln -s "$p" "$rz/sys/$t"; done
printf 'CH\t+4723+00832\tEurope/Zurich\nDE\t+5230+01322\tEurope/Berlin\n' > "$rz/zone.tab"
printf 'CH,DE,LI\t+4723+00832\tEurope/Zurich\nUS\t+4042-07400\tAmerica/New_York\n' > "$rz/zone1970.tab"
printf '#!/bin/sh\necho "$*" > "%s/iw.out"\n' "$rz" > "$rz/iw"; chmod 0755 "$rz/iw"
rd() {   # time zone -> what "iw" was called with
    echo "$1" > "$rz/tz"; rm -f "$rz/iw.out"
    env -i PATH="$rz/sys" SIMPLEOS_ZONEINFO="$rz" SIMPLEOS_TIMEZONE_FILE="$rz/tz" SIMPLEOS_LOCALTIME=/nonexistent SIMPLEOS_IW="$rz/iw" \
        "$rz/sys/sh" $RD; cat "$rz/iw.out" 2>/dev/null
}
check "simpleos-regdom: Europe/Zurich -> CH"  '[ "$(rd Europe/Zurich)" = "reg set CH" ]'
check "simpleos-regdom: America/New_York (only in zone1970.tab shape) -> US" '[ "$(rd America/New_York)" = "reg set US" ]'
check "simpleos-regdom: UTC sets no country" '[ -z "$(rd UTC)" ]'
check "simpleos-regdom: odd time zone text reaches iw" '[ -z "$(rd "Europe/Zu;rich")" ]'
# The link wins over a stale /etc/timezone (timedatectl only changes /etc/localtime)
mkdir -p "$rz/zoneinfo/Europe"; ln -s "$rz/zoneinfo/Europe/Berlin" "$rz/localtime"
check "simpleos-regdom: a stale /etc/timezone beats the time zone set in Date & Time" \
      '[ "$(echo Europe/Zurich > "$rz/tz"; rm -f "$rz/iw.out"; env -i PATH="$rz/sys" SIMPLEOS_ZONEINFO="$rz" SIMPLEOS_TIMEZONE_FILE="$rz/tz" \
           SIMPLEOS_LOCALTIME="$rz/localtime" SIMPLEOS_IW="$rz/iw" "$rz/sys/sh" $RD; cat "$rz/iw.out" 2>/dev/null)" = "reg set DE" ]'
rm -rf "${rz:?}"

# #99: the tests above import Python tools with SourceFileLoader, which leaves bytecode next to them
# (/usr/local/bin/__pycache__, ~450 KB) – no package owns it, updates never remove it, running the tools never uses it
find /usr/local/bin /usr/local/lib/simpleos -name __pycache__ -type d -prune -exec rm -rf {} + 2>/dev/null || true
check "Python bytecode of the tests left in the image (#99)" \
      "[ -z \"\$(find /usr/local/bin /usr/local/lib/simpleos -name '*.pyc' 2>/dev/null | head -n 1)\" ]"
# #198: the Python tools share /usr/local/lib/simpleos/python/simpleos – it must load without any environment, translate,
# and a root helper that imports it (progress-filter under simpleos-system-setup) must not leave __pycache__ there
check "shared Python module: does not load or does not translate (#198)" \
      "env -i LANGUAGE=de PATH=/usr/bin:/bin python3 -B -c \"import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python')
from simpleos.i18n import _, N_
assert _('Users') == 'Benutzer' and N_('Users') == 'Users', _('Users')\" &&
       [ \$(grep -rlx 'sys.path.insert(0, \"/usr/local/lib/simpleos/python\")' /usr/local/bin /usr/local/sbin /usr/local/lib/simpleos | wc -l) -ge 16 ]"
check "shared Python module: a root helper leaves __pycache__ in /usr/local (#198, #99)" \
      "printf 'pmstatus:x:50:x\\n' | /usr/local/lib/simpleos/progress-filter apt >/dev/null 2>&1; [ -z \"\$(find /usr/local/lib/simpleos/python -name __pycache__)\" ]"
# #198: notifications of the Python tools go through simpleos.notify – category x-simpleos (the dunst battery filter
# lets them through), the tool's name; ask() is True only for a click on the button or the notification
nm=$(mktemp -d); printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> %s/calls; echo "${ANSWER:-}"\n' "$nm" > "$nm/notify-send"; chmod 0755 "$nm/notify-send"
check "shared Python module: notify()/ask() without category x-simpleos, app name or expiry (#198)" \
      "env PATH=$nm:/usr/bin:/bin ANSWER=open python3 -B -c \"import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python')
from simpleos.notify import notify, ask
notify('T', 'body', 'SOS Bridge', 'x-icon', expire_ms=8000)
assert ask('T', 'q', 'Open', 'SOS Bridge', 'x-icon')\" &&
       grep -qx -- '-u normal -c x-simpleos -a SOS Bridge -i x-icon -t 8000 T body' $nm/calls &&
       grep -q -- '-c x-simpleos -a SOS Bridge -i x-icon -A open=Open -A default=Open T q' $nm/calls &&
       ! env PATH=$nm:/usr/bin:/bin ANSWER= python3 -B -c \"import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python')
from simpleos.notify import ask; assert ask('T', 'q', 'Open', 'A', 'i')\" 2>/dev/null"
rm -rf "$nm"
# #198: the Python tools' logs go through simpleos.log – $XDG_CACHE_HOME, else ~/.cache, a test home wins; a log that
# cannot be written is skipped without an exception; the tools that had their own copy use it
lg=$(mktemp -d); : > "$lg/file"   # a file where the folder would go: mkdir fails even for root
check "shared Python module: log() path, prefix or error handling wrong (#198)" \
      "env -i HOME=$lg/h XDG_CACHE_HOME=$lg/x PATH=/usr/bin:/bin python3 -B -c \"import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python')
from pathlib import Path
from simpleos.log import log, log_path
assert log_path('t') == Path('$lg/x/t.log') and log_path('t', '$lg/t') == Path('$lg/t/.cache/t.log'), log_path('t')
log('t', 'one  \\n', 'p: '); log('t', 'two', home='$lg/t'); log('t', 'x', home='$lg/file')\" &&
       [ \"\$(cat $lg/x/t.log)\" = 'p: one' ] && [ \"\$(cat $lg/t/.cache/t.log)\" = two ] &&
       env -i HOME=$lg/h PATH=/usr/bin:/bin python3 -B -c \"import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python')
from simpleos.log import log_path; assert str(log_path('t')) == '$lg/h/.cache/t.log'\" &&
       ! grep -n 'environ.get(\"XDG_CACHE_HOME\"\|\".cache/simpleos-' /usr/local/bin/simpleos-windows-app /usr/local/bin/simpleos-drivers \
           /usr/local/bin/simpleos-control-center $CCUI /usr/local/lib/simpleos/gtk-accent /usr/local/lib/simpleos/home-folders"
rm -rf "$lg"
# #198: the Python tools ask simpleos.live instead of starting simpleos-live --check – both must give the same answer
lc=$(mktemp -d); echo 'BOOT_IMAGE=/live/vmlinuz boot=live components quiet' > "$lc/live"; echo 'BOOT_IMAGE=/vmlinuz root=UUID=x ro quiet' > "$lc/inst"
for case in "SIMPLEOS_LIVE=1" "SIMPLEOS_LIVE=0" "SIMPLEOS_CMDLINE=$lc/live" "SIMPLEOS_CMDLINE=$lc/inst" "SIMPLEOS_CMDLINE=$lc/missing"; do
    check "simpleos.live and simpleos-live --check disagree ($case, #198)" \
          "sh_rc=0; env -i PATH=/usr/bin:/bin $case /usr/local/bin/simpleos-live --check || sh_rc=1
           py_rc=0; env -i PATH=/usr/bin:/bin $case python3 -B -c \"import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python')
from simpleos.live import is_live; sys.exit(0 if is_live() else 1)\" || py_rc=1
           [ \$sh_rc = \$py_rc ]"
done
check "simpleos.live: boot=live not recognized (#198)" \
      "env -i SIMPLEOS_CMDLINE=$lc/live python3 -B -c \"import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python')
from simpleos.live import is_live; assert is_live()\""
rm -rf "$lc"
# #198: the Search finds Flatpak programs also when XDG_DATA_DIRS lacks Flatpak's exports (simpleos.desktop.app_dirs),
# with the name in the person's language; the user's own copy of a launcher hides the system one
fd=$(mktemp -d); mkdir -p "$fd/data/flatpak/exports/share/applications" "$fd/data/applications"
printf '[Desktop Entry]\nType=Application\nName=Test Flat\nName[de]=Testflach\nExec=true\n' > "$fd/data/flatpak/exports/share/applications/org.test.Flat.desktop"
printf '[Desktop Entry]\nType=Application\nName=Own Copy\nExec=true\n' > "$fd/data/applications/org.test.Flat2.desktop"
cp "$fd/data/applications/org.test.Flat2.desktop" "$fd/data/flatpak/exports/share/applications/"
sed -i 's/Own Copy/System Copy/' "$fd/data/flatpak/exports/share/applications/org.test.Flat2.desktop"
check "Search: a Flatpak program missing, its name not translated or the user's copy not first (#198)" \
      "env -i HOME=$fd XDG_DATA_HOME=$fd/data XDG_DATA_DIRS=/usr/share LANG=de_DE.UTF-8 PATH=/usr/bin:/bin python3 -B -c \"$PYLOAD
names = {d: e['Name'] for d, _p, e in load('s', '/usr/local/bin/simpleos-search').apps()}
assert names.get('org.test.Flat.desktop') == 'Testflach' and names.get('org.test.Flat2.desktop') == 'Own Copy', names\""
rm -rf "$fd"
# #198: the Setup Wizard's "done" mark follows XDG_CONFIG_HOME like What's New (simpleos.paths) – the wizard does not
# come back at sign-in, and both tools read the same file
xc=$(mktemp -d); mkdir -p "$xc/cfg/simpleos"; touch "$xc/cfg/simpleos/wizard-done"
check "Setup Wizard: wizard-done in \$XDG_CONFIG_HOME not seen, or What's New reads another file (#198)" \
      "env -i HOME=$xc XDG_CONFIG_HOME=$xc/cfg SIMPLEOS_LIVE=0 PATH=/usr/bin:/bin timeout 20 python3 -B /usr/local/bin/simpleos-welcome-wizard --first-run </dev/null >/dev/null 2>&1 &&
       env -i HOME=$xc XDG_CONFIG_HOME=$xc/cfg python3 -B -c \"$PYLOAD
wn = load('wn', '/usr/local/bin/simpleos-whats-new'); import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python')
from simpleos.paths import wizard_done
assert wn.WIZARD_DONE == wizard_done() and wizard_done().is_file() and wizard_done('/x') == __import__('pathlib').Path('/x/.config/simpleos/wizard-done')\""
rm -rf "$xc"
# #192: the Apps launcher (rofi -show drun) finds the file manager under "files" / "Dateien" / "fichiers" (hook 07:
# a copy of Thunar's launcher with one more keyword, otherwise unchanged), and Enter on text without a matching program
# opens the Simple OS search with that text (Rofi patch 0003, simpleos-search --query) instead of "Failed to execute"
th=/usr/local/share/applications/thunar.desktop
check "Apps launcher: \"Dateien\"/\"files\"/\"fichiers\" does not find the file manager (#192)" \
      "(for l in en_US:files de_DE:Dateien fr_FR:fichiers; do
           env -i LANG=\${l%%:*}.UTF-8 python3 -B -c \"import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python')
from simpleos.desktop import read_desktop
assert '\${l#*:}' in read_desktop('$th', localized=True).get('Keywords', '').split(';')\" || exit 1
       done)"
check "Apps launcher: the Thunar copy differs from Thunar's own launcher in more than the keywords (#192)" \
      "[ \"\$(grep -v '^Keywords\\|^X-SimpleOS-Override=' $th)\" = \"\$(grep -v '^Keywords' /usr/share/applications/thunar.desktop)\" ]"
check "Rofi: text without a matching program is run as a command instead of opening the search (patch 0003, #192)" \
      "grep -aq '/usr/local/bin/simpleos-search' /usr/bin/rofi"   # the program, not Simple OS's wrapper in /usr/local/bin
qr=$(mktemp -d); printf '#!/bin/sh\nfor a in "$@"; do printf "%%s\\n" "$a"; done > %s/args\n' "$qr" > "$qr/rofi"; chmod 0755 "$qr/rofi"
check "Search: --query TEXT does not open the window with the text typed in (#192)" \
      "env -i HOME=$qr PATH=$qr:/usr/bin:/bin python3 -B /usr/local/bin/simpleos-search --query 'xyzzy dateien' &&
       grep -A1 -x -- -filter $qr/args | tail -1 | grep -qx 'xyzzy dateien'"
rm -rf "$qr"
check "a Python tool calls notify-send without category x-simpleos (the battery filter may hide it, #198)" \
      "! for f in \$(grep -rl 'notify-send' /usr/local/bin /usr/local/sbin /usr/local/lib/simpleos); do
           head -1 \$f | grep -q python || case \$f in *.py) ;; *) continue ;; esac
           grep -q 'x-simpleos' \$f || echo \$f
       done | grep ."
pb=$(mktemp -d); mkdir -p "$pb/bin/__pycache__" "$pb/lib/simpleos/__pycache__"
touch "$pb/bin/simpleos-calendar" "$pb/bin/__pycache__/simpleos-calendar.cpython-311.pyc" "$pb/lib/simpleos/__pycache__/x.pyc"
env -i SIMPLEOS_LOCAL="$pb" sh /usr/share/simpleos/edition/migrations/system/090-python-bytecode >/dev/null 2>&1 || true
check "Update to 1.0.7 keeps the bytecode of older images, or removes more (migration 090)" \
      "[ -x /usr/share/simpleos/edition/migrations/system/090-python-bytecode ] && [ ! -e $pb/bin/__pycache__ ] &&
       [ ! -e $pb/lib/simpleos/__pycache__ ] && [ -e $pb/bin/simpleos-calendar ]"
rm -rf "${pb:?}"

# Nothing of the tests in a home folder of the image: /home holds only the live account (a test once left /home/aaron,
# and an account of that name could never sign in); the tests' logs in /root/.cache are removed
rm -f /root/.cache/simpleos-*.log 2>/dev/null || true
check "A test left a folder in /home of the image (only the live account 'simple' belongs there)" \
      "[ \"\$(ls -A /home)\" = simple ]"
sh_home=$(mktemp -d); mkdir -p "$sh_home/home/aaron/.cache" "$sh_home/skel/.config"
touch "$sh_home/home/aaron/.cache/simpleos-report.log" "$sh_home/skel/.bashrc"
printf 'root:x:0:0::/root:/bin/bash\n' > "$sh_home/passwd"
env -i SIMPLEOS_HOME="$sh_home/home" SIMPLEOS_PASSWD="$sh_home/passwd" SIMPLEOS_SKEL="$sh_home/skel" SIMPLEOS_TEST=1 \
    sh /usr/share/simpleos/edition/migrations/system/110-stray-home >/dev/null 2>&1 || true
check "Update: the image's /home/aaron is not removed (migration 110)" "[ ! -e $sh_home/home/aaron ]"
mkdir -p "$sh_home/home/aaron/.cache" && touch "$sh_home/home/aaron/.cache/simpleos-report.log"
printf 'aaron:x:1001:1001:Aaron,,,:%s/home/aaron:/bin/bash\n' "$sh_home" > "$sh_home/passwd"
out=$(env -i SIMPLEOS_HOME="$sh_home/home" SIMPLEOS_PASSWD="$sh_home/passwd" SIMPLEOS_SKEL="$sh_home/skel" SIMPLEOS_TEST=1 \
      sh /usr/share/simpleos/edition/migrations/system/110-stray-home 2>&1)
check "Update: an account 'aaron' with root's home is not repaired (migration 110)" \
      "printf '%s' \"\$out\" | grep -q 'RUN: chown -R 1001:1001' && [ -e $sh_home/home/aaron/.bashrc ] && [ ! -e $sh_home/home/aaron/.cache/simpleos-report.log ]"
rm -rf "${sh_home:?}"
uh_home=$(mktemp -d); mkdir -p "$uh_home/etc/home/olga"
printf 'root:x:0:0::/root:/bin/bash\npax:x:1000:1000:Pax:/home/pax:/bin/bash\n' > "$uh_home/etc/passwd"
printf 'sudo:x:27:pax\n' > "$uh_home/etc/group"; printf 'UID_MIN 1000\nUID_MAX 60000\n' > "$uh_home/etc/login.defs"
check "Users: a new account takes over an existing folder in /home (it could never sign in)" \
      "printf 'pw\\n' | env SIMPLEOS_USERS_TEST=1 SIMPLEOS_USERS_ETC=$uh_home/etc SIMPLEOS_USERS_CALLER=pax /usr/local/sbin/simpleos-users-helper --create olga Olga standard >/dev/null 2>&1; [ \$? -eq 6 ] &&
       printf 'pw\\n' | env SIMPLEOS_USERS_TEST=1 SIMPLEOS_USERS_ETC=$uh_home/etc SIMPLEOS_USERS_CALLER=pax /usr/local/sbin/simpleos-users-helper --create max Max standard >/dev/null 2>&1"
rm -rf "${uh_home:?}"

# #214: the shell tools that include common.sh ask sos_is_live (the one rule of simpleos-live --check), no own copy
check "a tool with common.sh checks the live session itself instead of sos_is_live (#214)" \
      "! grep -l '^[^#]*simpleos-live --check' \$(grep -l 'lib/simpleos/common.sh' /usr/local/bin/simpleos-*) | grep . &&
       ( . /usr/local/lib/simpleos/common.sh; SIMPLEOS_LIVE=1 sos_is_live && ! SIMPLEOS_LIVE=0 sos_is_live )"
