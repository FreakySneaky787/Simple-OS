new_sandbox; helper_mocks   # this part's own $wt and dummies (01-sandbox.sh, #222)
clip_mocks
# ---- Power (simpleos-power): turn off the screen after … via xset, saved
printf '#!/bin/sh\necho "xset $*" >> "$WT/xset"\n' > "$wt/mock/xset"
chmod 0755 "$wt/mock/xset"
PW=/usr/local/bin/simpleos-power
rm -f "$wt/home/.config/simpleos/power"
# Battery protection: fixed dummies instead of /sys (the build machine can itself be a laptop with a charge limit)
#   none      no battery with a charge limit      lenovo    ideapad_acpi conservation_mode = 0
#   thinkpad  BAT0 with end 100 / start 90 (the start must go below the end)
cl=$wt/charge
mkdir -p "$cl/none/ps" "$cl/none/ideapad" "$cl/lenovo/ps" "$cl/lenovo/ideapad/VPC2004:00" "$cl/thinkpad/ps/BAT0" "$cl/thinkpad/ideapad"
echo 0 > "$cl/lenovo/ideapad/VPC2004:00/conservation_mode"
echo 100 > "$cl/thinkpad/ps/BAT0/charge_control_end_threshold"
echo 90 > "$cl/thinkpad/ps/BAT0/charge_control_start_threshold"
chl() { echo "SIMPLEOS_POWER_SUPPLY=$cl/$1/ps SIMPLEOS_IDEAPAD=$cl/$1/ideapad"; }
hcase "$PW --get" "default 10 minutes, without a charge limit" "" "$(chl none)" "" \
    '[ "$(cat $S/out)" = "screen_off=10
lock=on
charge_limit=unsupported" ]'
check "simpleos-power: --charge-limit without support reports success" \
      "! env HOME=$wt/home $(chl none) $PW --charge-limit on >/dev/null 2>&1 && [ ! -e $wt/home/.config/simpleos/power ]"
hcase "$PW --charge-limit on" "Lenovo on" "" "$(chl lenovo)" "" \
    'grep -qx 1 "$cl/lenovo/ideapad/VPC2004:00/conservation_mode" && grep -qx "charge_limit=on" $wt/home/.config/simpleos/power'
hcase "$PW --charge-limit status" "Lenovo status" "" "$(chl lenovo)" "" '[ "$(cat $S/out)" = on ]'
echo 0 > "$cl/lenovo/ideapad/VPC2004:00/conservation_mode"
hcase "$PW --apply" "login sets your own choice again" "" "$(chl lenovo)" "" 'grep -qx 1 "$cl/lenovo/ideapad/VPC2004:00/conservation_mode"'
hcase "$PW --charge-limit off" "Lenovo off" "" "$(chl lenovo)" "" \
    'grep -qx 0 "$cl/lenovo/ideapad/VPC2004:00/conservation_mode" && grep -qx "charge_limit=off" $wt/home/.config/simpleos/power'
hcase "$PW --charge-limit on" "ThinkPad: end 80, start below it" "" "$(chl thinkpad)" "" \
    'grep -qx 80 $cl/thinkpad/ps/BAT0/charge_control_end_threshold && grep -qx 75 $cl/thinkpad/ps/BAT0/charge_control_start_threshold'
hcase "$PW --charge-limit off" "ThinkPad: end 100, start 0" "" "$(chl thinkpad)" "" \
    'grep -qx 100 $cl/thinkpad/ps/BAT0/charge_control_end_threshold && grep -qx 0 $cl/thinkpad/ps/BAT0/charge_control_start_threshold'
check "simpleos-power: invalid --charge-limit value accepted" "! env HOME=$wt/home $PW --charge-limit 50 >/dev/null 2>&1"
check "udev: charge limit not writable for administrators" \
      "grep -q 'DRIVER==\"ideapad_acpi\".*conservation_mode.*chgrp sudo' /etc/udev/rules.d/60-simpleos-charge-limit.rules &&
       grep -q 'ATTR{type}==\"Battery\".*charge_control_end_threshold.*chgrp sudo' /etc/udev/rules.d/60-simpleos-charge-limit.rules"
# Power profiles: powerprofilesctl dummy, PPD=vm (only balanced/power-saver, placeholder) | down (service off);
# detail lines ("CpuDriver:\tintel_pstate", "Degraded:   no") must not count as a profile
cat > "$wt/mock/powerprofilesctl" <<'MOCK'
#!/bin/sh
case "$1" in
    list)
        [ "$PPD" = down ] && exit 1
        if [ "$PPD" = vm ]; then printf '* balanced:\n    PlatformDriver:\tplaceholder\n\n  power-saver:\n    PlatformDriver:\tplaceholder\n'; exit 0; fi
        printf '  performance:\n    CpuDriver:\tintel_pstate\n    Degraded:   no\n\n* balanced:\n    CpuDriver:\tintel_pstate\n\n  power-saver:\n    CpuDriver:\tintel_pstate\n' ;;
    set) echo "set $2" >> "$WT/ppd"; exit "${PPD_RC:-0}" ;;
esac
MOCK
chmod 0755 "$wt/mock/powerprofilesctl"
hcase "$PW --profile" "read profiles" "" "" "" '[ "$(cat $S/out)" = "current=balanced
available=performance balanced power-saver" ]'
hcase "$PW --profile" "VM: without Performance" "" "PPD=vm" "" 'grep -qx "available=balanced power-saver" $S/out'
hcase "$PW --profile" "service off" "" "PPD=down" "" '[ "$(cat $S/out)" = "current=unsupported" ]'
hcase "$PW --profile" "powerprofilesctl missing" "powerprofilesctl" "" "" '[ "$(cat $S/out)" = "current=unsupported" ]'
hcase "$PW --profile power-saver" "set the profile" "" "" "" 'grep -qx "set power-saver" $S/ppd'
check "simpleos-power: error when changing the profile not reported" \
      "! env -i HOME=$wt/home WT=$S PATH=$wt/mock:/usr/bin:/bin PPD_RC=1 $PW --profile performance >/dev/null 2>&1"
check "simpleos-power: unknown profile accepted" "! env -i HOME=$wt/home PATH=$wt/mock:/usr/bin:/bin $PW --profile turbo >/dev/null 2>&1"
rm -f "$wt/home/.config/simpleos/power"
hcase "$PW --screen-off 5" "5 minutes" "" "DISPLAY=:0" "" \
    'grep -qx "xset s 300 300 +dpms dpms 300 300 300" $S/xset && grep -qx "screen_off=5" $wt/home/.config/simpleos/power'
hcase "$PW --apply" "login applies it" "" "DISPLAY=:0" "" 'grep -qx "xset s 300 300 +dpms dpms 300 300 300" $S/xset'
hcase "$PW --screen-off 0" "never" "" "DISPLAY=:0" "" 'grep -qx "xset s off -dpms" $S/xset'
check "simpleos-power: invalid value accepted" "! env HOME=$wt/home $PW --screen-off 9999 >/dev/null 2>&1"
rm -f "$wt/home/.config/simpleos/power"

# Since 1.0.4: laptops (xfce4-power-manager owns screen blanking and DPMS, source xfpm-power.c / xfpm-dpms.c) get the
# setting through xfconf, PCs through xset; lock when the screen turns off (xss-lock); "video playing" = --inhibit
pw=$wt/pw; mkdir -p "$pw/lap" "$pw/pc"
printf '#!/bin/sh\nexit 0\n' > "$pw/lap/simpleos-battery"
printf '#!/bin/sh\nexit 1\n' > "$pw/pc/simpleos-battery"
printf '#!/bin/sh\necho "xss-lock $*" >> "$WT/xss"\n' > "$pw/xss-lock"
printf '#!/bin/sh\necho "pkill $*" >> "$WT/xss"\n' > "$pw/pkill"
printf '#!/bin/sh\nexec "$@"\n' > "$pw/setsid"
ln -s /usr/local/bin/simpleos-live "$pw/simpleos-live"   # the real one: SIMPLEOS_LIVE=1/0 decides
printf '#!/bin/sh\ncase "$*" in *" -s "*) echo "$*" >> "$WT/xfconf" ;; *) echo "$XQ_CUR" ;; esac\n' > "$pw/xfconf-query"
chmod 0755 "$pw"/* "$pw/lap/simpleos-battery" "$pw/pc/simpleos-battery"
pwr() {   # lap|pc [ENV=VALUE] -- args
    kind=$1; shift; extra=
    while [ "$1" != -- ]; do extra="$extra $1"; shift; done; shift
    rm -rf "${S:?}"; mkdir -p "$S"
    # shellcheck disable=SC2086
    $ENV -i HOME="$wt/home" WT="$S" DISPLAY=:0 $extra PATH="$pw/$kind:$pw:$wt/mock:$wt/sys" "$wt/sys/sh" "$PW" "$@" >"$S/out" 2>&1
}
# the xss-lock dummy runs in the background (setsid … &) and pkill already created $S/xss: wait for its own line,
# otherwise it lands late in the next test's $S (the live-session check below then failed now and then)
xss_started() { for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do grep -q "^xss-lock" "$S/xss" 2>/dev/null && break; sleep 0.1; done; }
rm -f "$wt/home/.config/simpleos/power"
pwr pc -- --screen-off 5
check "simpleos-power: PC without a battery does not use xset" \
      'grep -qx "xset s 300 300 +dpms dpms 300 300 300" $S/xset && [ ! -e $S/xfconf ]'
# #167: restart / shut down with the screen dark first; a password prompt never waits behind a black screen
pwr pc -- --restart
check "simpleos-power --restart: screen not dark first, or not restarted" \
      '[ "$(cat $S/xset)" = "xset dpms force off" ] && [ "$(cat $S/power)" = "systemctl --no-ask-password reboot" ]'
# 1.2.2 update test: "force off" starts the X screensaver, xss-lock locked, the lock screen is a second session and
# logind wanted a password – "Restart" ended at the lock screen. xss-lock is stopped first and not started again
check "simpleos-power --restart: xss-lock not stopped before the screen goes dark (Restart ends at the lock screen)" \
      '[ "$(cat $S/xss)" = "pkill -U $(id -u) -x xss-lock" ]'
pwr pc NOASK_RC=1 SIMPLEOS_LIVE=0 -- --shut-down
xss_started
check "simpleos-power --shut-down: password needed -> xss-lock not started again (no lock when the screen turns off)" \
      '[ "$(cat $S/xss)" = "pkill -U $(id -u) -x xss-lock
pkill -U $(id -u) -x xss-lock
xss-lock -- simpleos-power --lock-now" ]'
check "simpleos-power --shut-down: password needed -> screen not back on before asking" \
      '[ "$(cat $S/xset)" = "xset dpms force off
xset dpms force on
xset s 300 300 +dpms dpms 300 300 300" ] && [ "$(cat $S/power)" = "systemctl --no-ask-password poweroff
systemctl -i poweroff" ]'
rc=0; pwr pc POWER_RC=1 -- --restart || rc=$?   # '|| rc=$?': a bare failing call ends the hook silently under set -e
check "simpleos-power --restart: refused, but exit code 0 (callers would not tell the user)" "[ $rc -ne 0 ]"
# (since #220 they go through the power menu, which restarts through simpleos-power)
check "Control Center: restart does not go through the power menu (#167, #220; search: part 60, update window: part 25)" \
      "pm=\$(mktemp -d) && printf '#!/bin/sh\\necho \"\$*\" > %s/ran\\n' \$pm > \$pm/pm && chmod 0755 \$pm/pm &&
       python3 -c \"$CCL; import time; c.desktop.POWERMENU = '\$pm/pm'; assert c.power_action('restart') is not False; time.sleep(1)\" &&
       grep -qx -- '--run restart' \$pm/ran && rm -rf \$pm"
pwr lap -- --screen-off 5
check "simpleos-power: laptop sets the times in xfce4-power-manager (xfpm sets DPMS itself at every plug/unplug)" \
      '(for k in blank-on-ac blank-on-battery dpms-on-ac-sleep dpms-on-ac-off dpms-on-battery-sleep dpms-on-battery-off; do
           grep -qx -- "-c xfce4-power-manager -n -t int -p /xfce4-power-manager/$k -s 5" $S/xfconf || exit 1
       done) && grep -qx -- "-c xfce4-power-manager -n -t bool -p /xfce4-power-manager/dpms-enabled -s true" $S/xfconf && [ ! -e $S/xset ]'
pwr lap -- --screen-off 0
check "simpleos-power: laptop, never: blanking 0 and DPMS off in xfce4-power-manager" \
      'grep -qx -- "-c xfce4-power-manager -n -t int -p /xfce4-power-manager/blank-on-ac -s 0" $S/xfconf &&
       grep -qx -- "-c xfce4-power-manager -n -t bool -p /xfce4-power-manager/dpms-enabled -s false" $S/xfconf'
pwr lap -- --screen-off 5
pwr lap XQ_CUR=5 -- --apply
check "simpleos-power --apply: laptop with the value already in xfconf starts no xfconf-query writes (faster sign-in)" '[ ! -e $S/xfconf ]'
check "simpleos-power --apply: laptop also sets the plain X times (base if xfce4-power-manager does not start)" \
      'grep -qx "xset s 300 300 +dpms dpms 300 300 300" $S/xset'
pwr lap XQ_CUR=10 -- --apply
check "simpleos-power --apply: laptop whose xfconf differs from the saved choice gets it" \
      'grep -qx -- "-c xfce4-power-manager -n -t int -p /xfce4-power-manager/blank-on-ac -s 5" $S/xfconf'
pwr pc -- --inhibit
check "simpleos-power --inhibit: PC keeps the screen on while a video plays" 'grep -qx "xset s off -dpms" $S/xset'
pwr lap -- --inhibit
check "simpleos-power --inhibit: on a laptop xfce4-power-manager does that (no xset)" '[ ! -e $S/xset ]'
# --uninhibit (the video ended, simpleos-screensaver): the saved time again – and never xss-lock (1.1.2: the service runs
# outside the session; the xss-lock that --apply restarted from there ran without a logind session and VT)
pwr pc SIMPLEOS_LIVE=0 -- --uninhibit
sleep 0.3
check "simpleos-power --uninhibit: PC gets the saved screen time back, xss-lock untouched" \
      'grep -qx "xset s 300 300 +dpms dpms 300 300 300" $S/xset && [ ! -e $S/xss ]'
pwr lap -- --uninhibit
check "simpleos-power --uninhibit: on a laptop nothing to do (no xset, no xss-lock)" '[ ! -e $S/xset ] && [ ! -e $S/xss ]'
# the names until 1.2.2: a screensaver service still running from before the update calls them (#213)
pwr pc -- --suspend
check "simpleos-power --suspend (old name of --inhibit) no longer works" 'grep -qx "xset s off -dpms" $S/xset'
pwr pc SIMPLEOS_LIVE=0 -- --resume
check "simpleos-power --resume (old name of --uninhibit) no longer works" 'grep -qx "xset s 300 300 +dpms dpms 300 300 300" $S/xset'
pwr pc -- --lock off
check "simpleos-power --lock off: saved, xss-lock stopped and not started" \
      'grep -qx "lock=off" $wt/home/.config/simpleos/power && grep -q "^pkill .*xss-lock" $S/xss && ! grep -q "^xss-lock" $S/xss'
pwr pc SIMPLEOS_LIVE=0 -- --lock on
xss_started
check "simpleos-power --lock on: saved, xss-lock follows the screensaver and locks through --lock-now" \
      'grep -qx "lock=on" $wt/home/.config/simpleos/power && grep -qx "xss-lock -- simpleos-power --lock-now" $S/xss'
# #88: xss-lock fires again while the login screen is in front (LightDM's own logind Lock signal, every screensaver
# cycle of the hidden session) – each extra dm-tool lock restarted the greeter until unlocking failed (black screen)
echo tty7 > "$wt/tty-active"
pwr pc XDG_VTNR=7 SIMPLEOS_TTY_ACTIVE=$wt/tty-active -- --lock-now
check "simpleos-power --lock-now: session in front -> dm-tool lock" 'grep -qx "dm-tool lock" $S/power'
echo tty8 > "$wt/tty-active"
pwr pc XDG_VTNR=7 SIMPLEOS_TTY_ACTIVE=$wt/tty-active -- --lock-now
check "simpleos-power --lock-now: login screen already in front (#88) -> no second lock" '[ ! -e $S/power ]'
pwr pc SIMPLEOS_TTY_ACTIVE=$wt/tty-active -- --lock-now
check "simpleos-power --lock-now: VT unknown -> locks as before" 'grep -qx "dm-tool lock" $S/power'
# 1.1.2: called without XDG_VTNR/XDG_SESSION_ID (a process of the systemd user manager): the account's graphical
# session from logind (show-user … Display) gives the VT
mkdir -p "$pw/pcsess"; cp "$pw/pc/simpleos-battery" "$pw/pcsess/"
cat > "$pw/pcsess/loginctl" <<'MOCK'
#!/bin/sh
case "$1" in
    show-user) echo c3 ;;
    show-session) [ "$2" = c3 ] && echo 7 ;;
esac
MOCK
chmod 0755 "$pw/pcsess/loginctl"
pwr pcsess SIMPLEOS_TTY_ACTIVE=$wt/tty-active -- --lock-now
check "simpleos-power --lock-now: without session variables the login screen in front is still seen (#88)" '[ ! -e $S/power ]'
echo tty7 > "$wt/tty-active"
pwr pcsess SIMPLEOS_TTY_ACTIVE=$wt/tty-active -- --lock-now
check "simpleos-power --lock-now: without session variables, desktop in front -> dm-tool lock" 'grep -qx "dm-tool lock" $S/power'
echo tty8 > "$wt/tty-active"
rm -rf "$pw/pcsess"
# #96: a lock that was just started counts – LightDM switches about a second later, in between the next request (power
# menu "Sleep" -> sleep signal -> xss-lock, LightDM's own Lock signal) still saw the desktop and locked a second time
mkdir -p "$wt/rt"; rm -f "$wt/rt/simpleos-lock"
echo tty7 > "$wt/tty-active"
pwr pc XDG_VTNR=7 SIMPLEOS_TTY_ACTIVE=$wt/tty-active XDG_RUNTIME_DIR=$wt/rt -- --lock-now
check "simpleos-power --lock-now: the lock is not noted for the next request (#96)" \
      'grep -qx "dm-tool lock" $S/power && t=$(cat $wt/rt/simpleos-lock) && [ $(($(date +%s) - t)) -le 2 ]'
pwr pc XDG_VTNR=7 SIMPLEOS_TTY_ACTIVE=$wt/tty-active XDG_RUNTIME_DIR=$wt/rt -- --lock-now
check "simpleos-power --lock-now: locks again right after a lock, before LightDM switched (#96)" '[ ! -e $S/power ]'
echo $(($(date +%s) - 10)) > "$wt/rt/simpleos-lock"
pwr pc XDG_VTNR=7 SIMPLEOS_TTY_ACTIVE=$wt/tty-active XDG_RUNTIME_DIR=$wt/rt -- --lock-now
check "simpleos-power --lock-now: an old lock (unlocked since) blocks a new one" 'grep -qx "dm-tool lock" $S/power'
# #234: a failed dm-tool lock must not leave the marker – the next request (xss-lock, sleep hook) would skip its lock
rm -f "$wt/rt/simpleos-lock"
rc=0; pwr pc XDG_VTNR=7 SIMPLEOS_TTY_ACTIVE=$wt/tty-active XDG_RUNTIME_DIR=$wt/rt DMTOOL_RC=1 -- --lock-now || rc=$?
echo "rc=$rc" > "$wt/rt.rc"   # with || – a plain failing call would end the hook (set -e)
check "simpleos-power --lock-now: a failed lock reported as done / its marker kept (#234)" \
      'grep -qx "dm-tool lock" $S/power && ! grep -qx "rc=0" $wt/rt.rc && [ ! -e $wt/rt/simpleos-lock ]'
rm -f "$wt/rt.rc"
rm -rf "$wt/tty-active" "${wt:?}/rt"
pwr pc SIMPLEOS_LIVE=1 -- --lock on
sleep 0.5   # an xss-lock started by mistake writes in the background – give it time to show up
check "simpleos-power --lock on: no xss-lock in the live session (password unknown)" '! grep -q "^xss-lock" $S/xss'
rc=0; pwr pc -- --lock maybe || rc=$?
check "simpleos-power --lock: invalid value accepted" '[ $rc -eq 2 ]'
check "simpleos-power: --lock status" '[ "$(env -i HOME=$wt/home $wt/sys/sh $PW --lock status)" = on ]'
rm -f "$wt/home/.config/simpleos/power"

# "Keep the screen on while a video plays" for PCs: org.freedesktop.ScreenSaver on the session bus, started by D-Bus
SSV=/usr/local/bin/simpleos-screensaver
check "$SSV: missing or not executable" "[ -x $SSV ] && $PYSYNTAX $SSV"
check "D-Bus: org.freedesktop.ScreenSaver is not started by simpleos-screensaver" \
      "grep -qx 'Name=org.freedesktop.ScreenSaver' /usr/local/share/dbus-1/services/org.freedesktop.ScreenSaver.service &&
       grep -qx 'Exec=$SSV' /usr/local/share/dbus-1/services/org.freedesktop.ScreenSaver.service"
cat > "$wt/ss-power" <<'MOCK'
#!/bin/sh
echo "$*" >> "$SSLOG"
MOCK
chmod 0755 "$wt/ss-power"
cat > "$wt/ss-test.py" <<'PY'
import sys, time
from gi.repository import Gio, GLib
b = Gio.bus_get_sync(Gio.BusType.SESSION, None)
def call(path, m, args=None, sig=None):
    return b.call_sync("org.freedesktop.ScreenSaver", path, "org.freedesktop.ScreenSaver", m,
                       GLib.Variant(sig, args) if sig else None, None, Gio.DBusCallFlags.NONE, -1, None).unpack()
c1 = call("/org/freedesktop/ScreenSaver", "Inhibit", ("firefox", "video"), "(ss)")[0]
c2 = call("/ScreenSaver", "Inhibit", ("mpv", "video"), "(ss)")[0]
assert c1 != c2
call("/org/freedesktop/ScreenSaver", "UnInhibit", (c1,), "(u)")
time.sleep(0.5)
assert open(sys.argv[1]).read().split() == ["--inhibit"], open(sys.argv[1]).read()
call("/ScreenSaver", "UnInhibit", (c2,), "(u)")
time.sleep(0.5)
assert open(sys.argv[1]).read().split() == ["--inhibit", "--uninhibit"], open(sys.argv[1]).read()
# a program that dies without UnInhibit
call("/org/freedesktop/ScreenSaver", "Inhibit", ("chromium", "video"), "(ss)")
b.close_sync(None)
PY
rm -f "$wt/ss.log"
check "simpleos-screensaver: Inhibit/UnInhibit over D-Bus (--inhibit at the first, --uninhibit after the last and when the program quits)" \
      "env SSLOG=$wt/ss.log SIMPLEOS_POWER=$wt/ss-power SIMPLEOS_IDLE_EXIT=2 SIMPLEOS_POWER_SUPPLY=$wt/nope DISPLAY=:0 \
         dbus-run-session -- python3 $wt/ss-test.py $wt/ss.log >$wt/ss.out 2>&1; rc=\$?; sleep 1
       { [ \$rc -eq 0 ] && [ \"\$(tr '\n' ' ' < $wt/ss.log)\" = '--inhibit --uninhibit --inhibit --uninhibit ' ]; } || { cat $wt/ss.out >&2; false; }"
check "simpleos-screensaver: answers on a laptop (xfce4-power-manager owns the name)" \
      "env SIMPLEOS_POWER_SUPPLY=$wt/nope PATH=$pw/lap:\$PATH timeout 5 $SSV"

# ---- Printing and scanning: CUPS with network discovery (Avahi), USB without drivers (ipp-usb), drivers for older devices
for svc in cups avahi-daemon; do
    check "service $svc not enabled (printers would not be found)" "systemctl is-enabled $svc >/dev/null 2>&1"
done
check "printer drivers missing (printer-driver-all)" "dpkg-query -W -f='\${Status}' printer-driver-all 2>/dev/null | grep -q 'install ok installed'"
check "libnss-mdns: network printers (*.local) cannot be resolved" "grep -qE '^hosts:.*mdns' /etc/nsswitch.conf"
check "sane-airscan not registered as a SANE backend" "grep -rqsx 'airscan' /etc/sane.d/dll.conf /etc/sane.d/dll.d/"
check "the live user may not set up printers (lpadmin)" "id -nG simple | tr ' ' '\n' | grep -qx lpadmin"
check "the live user is no longer in sudo" "id -nG simple | tr ' ' '\n' | grep -qx sudo"
check "Calamares: new users without lpadmin/scanner" \
      "grep -qx '    - lpadmin' /etc/calamares/modules/users.conf && grep -qx '    - scanner' /etc/calamares/modules/users.conf"

# ---- Protection and maintenance (15-system, hook 12): firewall, earlyoom, power profiles, thermald, firmware updates
check "firewall: does not start at boot (ENABLED=yes missing)" "grep -qx 'ENABLED=yes' /etc/ufw/ufw.conf"
check "firewall: incoming not blocked by default" "grep -qx 'DEFAULT_INPUT_POLICY=\"DROP\"' /etc/default/ufw"
check "firewall: printer discovery (mDNS) would be blocked" \
      "grep -q -- '-A ufw-before-input -p udp -d 224.0.0.251 --dport 5353 -j ACCEPT' /etc/ufw/before.rules &&
       grep -q -- '-A ufw6-before-input -p udp -d ff02::fb --dport 5353 -j ACCEPT' /etc/ufw/before6.rules"
for u in ufw.service earlyoom.service power-profiles-daemon.service thermald.service fwupd-refresh.timer; do
    check "service $u not enabled" "systemctl is-enabled $u >/dev/null 2>&1"
done
check "tlp installed (does not get along with power-profiles-daemon)" "! dpkg-query -W -f='\${Status}' tlp 2>/dev/null | grep -q 'install ok installed'"
check "thermald also runs on AMD (abort -> 'failed')" \
      "grep -qx 'ExecCondition=/bin/grep -qm1 GenuineIntel /proc/cpuinfo' /etc/systemd/system/thermald.service.d/10-simpleos-intel.conf"
check "fwupd: signed EFI part missing (BIOS updates with Secure Boot)" \
      "dpkg-query -W -f='\${Status}' fwupd-amd64-signed 2>/dev/null | grep -q 'install ok installed'"
check "fwupd: LVFS not switched on" "grep -qx 'Enabled=true' /etc/fwupd/remotes.d/lvfs.conf"
# earlyoom: systemd splits $EARLYOOM_ARGS at spaces and knows no quotes there -> patterns without both;
# it must protect the desktop, but not browsers
eo=$(sed -n 's/^EARLYOOM_ARGS="\(.*\)"$/\1/p' /etc/default/earlyoom)
eoavoid=$(printf '%s\n' "$eo" | sed -n 's/.*--avoid \([^ ]*\).*/\1/p')
check "earlyoom: limits missing" "printf '%s\n' \"\$eo\" | grep -q -- '-m 5 -s 10'"
check "earlyoom: pattern with quotes (systemd passes them on literally)" "! printf '%s\n' \"\$eo\" | grep -q \"[\\\"']\""
for pr in Xorg openbox tint2 lightdm pipewire NetworkManager; do
    check "earlyoom: would end $pr" "printf '%s\n' '$pr' | grep -qE \"\$eoavoid\""
done
for pr in firefox-esr chromium steam; do
    check "earlyoom: protects $pr (browsers/games must be allowed to be ended)" "! printf '%s\n' '$pr' | grep -qE \"\$eoavoid\""
done
# Root helper: --firewall only on its own and only on/off
check "helper: --firewall with an invalid value accepted" "SIMPLEOS_SETUP_DRYRUN=1 $SSU --firewall evil >/dev/null 2>&1; [ \$? -eq 2 ]"
check "helper: --firewall can be mixed with other actions" \
      "SIMPLEOS_SETUP_DRYRUN=1 $SSU --firewall on --gaming >/dev/null 2>&1; a=\$?; SIMPLEOS_SETUP_DRYRUN=1 $SSU --upgrade --firewall off >/dev/null 2>&1; b=\$?;
       SIMPLEOS_SETUP_DRYRUN=1 $SSU --firewall on --drivers intel-microcode >/dev/null 2>&1; c=\$?; [ \$a -eq 2 ] && [ \$b -eq 2 ] && [ \$c -eq 2 ]"
# Firmware in the update: functions from the helper with a fwupdmgr dummy (FW=1: update available, FWRC=power|fail), VIRT=1: VM
fw=$(mktemp -d)
mkdir -p "$fw/bin"
sed -n '/^FWUPD_OPTS=/p;/^fw_refresh() {/,/^}/p;/^fw_pending() {/,/^}/p;/^fw_update() {/,/^}/p' $SSU > "$fw/fn.sh"
echo '_t() { printf "%s" "$1"; }   # translations (#43): English in the test' >> "$fw/fn.sh"
sed -n 's/^\(c_run() {.*}\)$/\1/p' /usr/local/lib/simpleos/i18n.sh >> "$fw/fn.sh"   # English, parseable output (#260)
sed -n '/^sos_fw_devices() {/,/^}/p' /usr/local/lib/simpleos/apt-sim.sh >> "$fw/fn.sh"   # the shared parser (#262)
cat > "$fw/bin/fwupdmgr" <<'MOCK'
#!/bin/sh
echo "fwupdmgr $*" >> "$R/calls"
case "$1" in
    refresh) exit 2 ;;
    get-updates) [ "$FW" = 1 ] || { printf '{\n  "Devices" : [ ]\n}\n'; exit 2; }
                 printf '{\n  "Devices" : [\n    {\n      "Name" : "System Firmware",\n      "Releases" : [\n        {}\n      ]\n    }\n  ]\n}\n' ;;
    update) case "$FWRC" in power) echo "System requires external power source"; exit 1 ;; fail) echo "Device write failed"; exit 1 ;; esac ;;
esac
MOCK
printf '#!/bin/sh\n[ "$VIRT" = 1 ]\n' > "$fw/bin/systemd-detect-virt"
chmod 0755 "$fw/bin/"*
fwrun() {   # $1 = case, $2 = function, rest = environment; output in $fw/$1/out, restart marker $fw/$1/rb
    _c=$1 _f=$2; shift 2
    mkdir -p "$fw/$_c"
    env R="$fw/$_c" PATH="$fw/bin:/usr/bin:/bin" "$@" sh -c ". $fw/fn.sh; REBOOT_FLAG=$fw/$_c/rb; $_f" > "$fw/$_c/out" 2>/dev/null
}
check "firmware: update not detected" "fwrun yes fw_pending FW=1"
check "firmware: 'pending' without an update anyway" "! fwrun no fw_pending FW=0"
check "firmware: searched in a VM" "! fwrun vm fw_pending FW=1 VIRT=1 && [ ! -e $fw/vm/calls ]"
# #262: one parser for the update window's list and the helper's "pending?" – the devices with a release, by name
check "firmware: the update window and the helper read fwupdmgr's list differently (#262)" \
      "[ \"\$(printf '{\n \"Devices\" : [\n  {\n   \"Name\" : \"System Firmware\",\n   \"Releases\" : [\n    { \"Name\" : \"1.2\" }\n   ]\n  },\n  {\n   \"Name\" : \"UEFI dbx\",\n   \"Releases\" : [ ]\n  }\n ]\n}\n' |
          sh -c '. /usr/local/lib/simpleos/apt-sim.sh; sos_fw_devices')\" = \"\$(printf 'System Firmware\nUEFI dbx')\" ]"
check "firmware: asks questions (options missing)" "grep -q '^fwupdmgr get-updates --json --assume-yes --no-unreported-check' $fw/yes/calls"
check "firmware: success without a restart hint" "fwrun ok fw_update && grep -qx 'FIRMWARE: installed' $fw/ok/out && [ -e $fw/ok/rb ]"
check "firmware: no hint without a charger" "fwrun power fw_update FWRC=power && grep -qx 'FIRMWARE: needs-power' $fw/power/out && [ ! -e $fw/power/rb ]"
check "firmware: an error aborts the system update" "fwrun fail fw_update FWRC=fail && grep -qx 'FIRMWARE: failed' $fw/fail/out"
rm -rf "${fw:?}"

# ---- Standard folders: in /etc/skel and for the live user, fixed English names, browser downloads go there
for home in /etc/skel /home/simple; do
    for d in Desktop Documents Downloads Music Pictures Pictures/Screenshots Videos Templates; do
        check "folder $d missing in $home" "[ -d '$home/$d' ]"
    done
    check "template 'Text Document.txt' missing in $home" "[ -f '$home/Templates/Text Document.txt' ]"
    for kv in DESKTOP=Desktop DOWNLOAD=Downloads DOCUMENTS=Documents MUSIC=Music PICTURES=Pictures VIDEOS=Videos TEMPLATES=Templates; do
        check "user-dirs.dirs: XDG_${kv%%=*}_DIR missing in $home" "grep -qx 'XDG_${kv%%=*}_DIR=\"\$HOME/${kv#*=}\"' '$home/.config/user-dirs.dirs'"
    done
    check "autostart: sidebar without standard folders in $home" "grep -q '^[^#]*/usr/local/lib/simpleos/home-folders\$' '$home/.config/openbox/autostart'"
    check "bookmarks with a placeholder path in $home (GTK needs the real home path)" "[ ! -e '$home/.config/gtk-3.0/bookmarks' ]"
done
uh=$(mktemp -d)
cp -a /etc/skel/. "$uh/"
check "xdg-user-dirs-update changes the Simple OS folders (e.g. creates Public)" \
      "env -i HOME=$uh PATH=/usr/bin:/bin LANG=en_US.UTF-8 xdg-user-dirs-update >/dev/null 2>&1 &&
       [ \"\$(env -i HOME=$uh PATH=/usr/bin:/bin xdg-user-dir DOWNLOAD)\" = '$uh/Downloads' ] && [ ! -e $uh/Public ]"
# Sidebar: home-folders (autostart) creates bookmarks with the real path at the first login, a second login
# leaves your own changes alone. #157: a new German/French account gets Dokumente, Bilder … / Documents, Images …
HF=/usr/local/lib/simpleos/home-folders
check "home-folders missing" "[ -x $HF ]"
hf() { rm -rf "${uh:?}"; mkdir -p "$uh"; cp -a /etc/skel/. "$uh/"; env -i HOME=$uh PATH=/usr/bin:/bin SIMPLEOS_HF_HOME=$uh SIMPLEOS_LIVE=0 "$@" $HF; }
check "home-folders: English bookmarks wrong" \
      "hf LANG=en_US.UTF-8 && grep -qx 'file://$uh/Downloads Downloads' $uh/.config/gtk-3.0/bookmarks && [ \$(wc -l < $uh/.config/gtk-3.0/bookmarks) -eq 5 ] && [ -d $uh/Documents ] && [ -f '$uh/Templates/Text Document.txt' ]"
# #173: a user-dirs.dirs without some entries ("" became Path(".")) gave no bookmarks at all, at every sign-in
check "home-folders: no bookmarks when user-dirs.dirs lacks entries (#173)" \
      "rm -rf $uh && mkdir -p $uh/.config $uh/Downloads && printf 'XDG_DOWNLOAD_DIR=\"\$HOME/Downloads\"\n' > $uh/.config/user-dirs.dirs &&
       env -i HOME=$uh PATH=/usr/bin:/bin SIMPLEOS_HF_HOME=$uh SIMPLEOS_LIVE=0 LANG=en_US.UTF-8 $HF &&
       grep -qx 'file://$uh/Downloads Downloads' $uh/.config/gtk-3.0/bookmarks"
check "home-folders: a new German account keeps English folder names (#157)" \
      "hf LANG=de_DE.UTF-8 && [ -d $uh/Dokumente ] && [ -d $uh/Bilder/Screenshots ] && [ -f $uh/Schreibtisch/simpleos-welcome.desktop ] && [ ! -e $uh/Documents ] &&
       [ \"\$(env -i HOME=$uh PATH=/usr/bin:/bin xdg-user-dir PICTURES)\" = '$uh/Bilder' ] && grep -qx 'file://$uh/Dokumente Dokumente' $uh/.config/gtk-3.0/bookmarks &&
       grep -qx de_DE $uh/.config/user-dirs.locale && [ -d $uh/Downloads ] && [ -d $uh/Vorlagen ]"
check "home-folders: a new French account keeps English folder names (#157)" \
      "hf LANG=fr_FR.UTF-8 && [ -d $uh/Images ] && [ -d '$uh/Téléchargements' ] && grep -q 'T%C3%A9l%C3%A9chargements Téléchargements' $uh/.config/gtk-3.0/bookmarks"
check "home-folders: renames the folders of an account that signed in before (#157)" \
      "rm -rf $uh && mkdir -p $uh && cp -a /etc/skel/. $uh/ && mkdir -p $uh/.config/simpleos && touch $uh/.config/simpleos/wizard-done &&
       env -i HOME=$uh PATH=/usr/bin:/bin SIMPLEOS_HF_HOME=$uh SIMPLEOS_LIVE=0 LANG=de_DE.UTF-8 $HF && [ -d $uh/Documents ] && [ ! -e $uh/Dokumente ]"
check "home-folders: renames folders in the live session" "hf LANG=de_DE.UTF-8 SIMPLEOS_LIVE=1 && [ -d $uh/Documents ]"
echo 'file:///mnt Mine' > "$uh/.config/gtk-3.0/bookmarks"
check "home-folders: overwrites your own bookmarks" \
      "env -i HOME=$uh PATH=/usr/bin:/bin SIMPLEOS_HF_HOME=$uh LANG=de_DE.UTF-8 $HF && [ \"\$(cat $uh/.config/gtk-3.0/bookmarks)\" = 'file:///mnt Mine' ]"
rm -rf "${uh:?}"

# ---- Thunar right-click: wallpaper, copy to clipboard, open as administrator (+ extract
#      via thunar-archive-plugin). file dummy: FILE_MIME = detected type
printf '#!/bin/sh\necho "${FILE_MIME:-image/png}"\n' > "$wt/mock/file"
printf '#!/bin/sh\necho "pcmanfm $*" >> "$WT/wall"\n' > "$wt/mock/pcmanfm"
printf '#!/bin/sh\necho "feh $*" >> "$WT/wall"\n' > "$wt/mock/feh"
printf '#!/bin/sh\necho "dbus-run-session $*" >> "$WT/dbus"\n' > "$wt/mock/dbus-run-session"
printf '#!/bin/sh\necho "mousepad $*"\n' > "$wt/mock/mousepad"
chmod 0755 "$wt/mock/file" "$wt/mock/pcmanfm" "$wt/mock/feh" "$wt/mock/dbus-run-session" "$wt/mock/mousepad"
mkdir -p "$wt/home/.config/pcmanfm/default" "$wt/files/My Folder"
printf '[*]\nwallpaper_mode=stretch\nwallpaper=/usr/share/backgrounds/simpleos/wallpaper.png\n' > "$wt/home/.config/pcmanfm/default/desktop-items-0.conf"
echo PNG > "$wt/files/photo & sun.png"
echo "hello clipboard" > "$wt/files/note.txt"
WPS=/usr/local/bin/simpleos-wallpaper
for t in sed find; do [ -e "$wt/sys/$t" ] || ln -s "$(command -v $t)" "$wt/sys/$t"; done
hcase "$WPS $wt/files/photo&sun.png" "file missing -> notification" "" "" "" 'grep -q "could not be opened" $S/notify && [ ! -e $S/wall ]'
# Path with spaces/& via a helper file (hcase splits arguments at spaces)
printf '#!/bin/sh\nexec %s "%s"\n' "$WPS" "$wt/files/photo & sun.png" > "$wt/wp-run"; chmod 0755 "$wt/wp-run"
hcase "$wt/wp-run" "set a picture (spaces, &)" "" "" "" \
    'grep -qF "pcmanfm --set-wallpaper=$wt/files/photo & sun.png --wallpaper-mode=crop" $S/wall &&
     grep -qxF "wallpaper=$wt/files/photo & sun.png" $wt/home/.config/pcmanfm/default/desktop-items-0.conf &&
     grep -qx "wallpaper_mode=crop" $wt/home/.config/pcmanfm/default/desktop-items-0.conf && [ ! -s $S/notify ]'
hcase "$WPS $wt/files/note.txt" "not a picture -> notification" "" "FILE_MIME=text/plain" "" 'grep -q "not a picture" $S/notify && [ ! -e $S/wall ]'
hcase "$WPS --default" "default" "" "" "" 'grep -q "set-wallpaper=/usr/share/backgrounds/simpleos/wallpaper.png" $S/wall'
# Several screens: pcmanfm has one settings file per screen. Without one, the second screen was black after signing in,
# with the trash and a second set of icons; "--set-wallpaper" only reached the first screen
DI=$wt/home/.config/pcmanfm/default/desktop-items
printf '#!/bin/sh\necho "pkill $*" >> "$WT/wall"\n[ -n "$PCM" ]\n' > "$wt/mock/pkill"; printf '#!/bin/sh\nexit 1\n' > "$wt/mock/pgrep"
printf '#!/bin/sh\nexec "$@"\n' > "$wt/mock/setsid"
printf '#!/bin/sh\necho "eDP-1 connected primary 1920x1080+0+0 (normal)"\n[ -z "$XR" ] || echo "HDMI-1 connected 1280x1024+1920+0 (normal)"\necho "DP-1 connected (normal)"\n' > "$wt/mock/xrandr"
chmod 0755 "$wt/mock/pkill" "$wt/mock/pgrep" "$wt/mock/setsid" "$wt/mock/xrandr"
printf '[*]\nwallpaper_mode=crop\nwallpaper=/usr/share/backgrounds/simpleos/wallpaper-day.png\nshow_wm_menu=1\nshow_trash=1\n[a.desktop]\nx=9\n' > "$DI-0.conf"
printf '[*]\nwallpaper_mode=color\ndesktop_bg=#000000\nshow_trash=1\n' > "$DI-1.conf"; rm -f "$DI-2.conf"
printf '[*]\nwallpaper_mode=fit\nwallpaper=/own.png\n' > "$DI-3.conf"
hcase "$WPS --screens" "a second screen is black after signing in, with its own icons" "" "" "" \
    '[ "$(cat $DI-1.conf)" = "$(printf "%s\n" "[*]" wallpaper_mode=crop wallpaper=/usr/share/backgrounds/simpleos/wallpaper-day.png \
         show_wm_menu=1 show_documents=0 show_trash=0 show_mounts=0 folder=)" ] && [ "$(cat $DI-1.conf)" = "$(cat $DI-2.conf)" ] &&
     [ ! -e $S/wall ] && grep -qx "show_trash=1" $DI-0.conf'
check "simpleos-wallpaper --screens: a picture chosen for one screen in pcmanfm is lost" "grep -qx 'wallpaper=/own.png' $DI-3.conf"
hcase "$WPS --redraw" "the picture is not drawn again after a screen came" "" "" "" \
    '[ "$(cat $S/wall)" = "feh --no-fehbg --bg-fill /usr/share/backgrounds/simpleos/wallpaper-day.png" ]'
hcase "$WPS --default" "several screens: the picture changes on the first one only" "" "XR=dual PCM=1" "" \
    'for _ in 1 2 3 4 5 6 7 8 9 10; do grep -q -- "--desktop" $S/wall && break; sleep 0.2; done; grep -qx "wallpaper=/usr/share/backgrounds/simpleos/wallpaper.png" $DI-1.conf && grep -q "^pkill .*-x pcmanfm\$" $S/wall &&
     [ "$(tail -n 1 $S/wall)" = "pcmanfm --desktop" ]'
hcase "$WPS --default" "one screen: pcmanfm is started again for nothing" "" "PCM=1" "" '! grep -q "pkill\|--desktop" $S/wall'
rm -f "$wt/mock/pkill" "$wt/mock/pgrep" "$wt/mock/setsid" "$wt/mock/xrandr" "$DI-1.conf" "$DI-2.conf" "$DI-3.conf"
printf '[*]\nwallpaper_mode=crop\nwallpaper=/usr/share/backgrounds/simpleos/wallpaper.png\n' > "$DI-0.conf"
CF=/usr/local/bin/simpleos-copy-file
hcase "$CF $wt/files/note.txt" "text file -> content" "" "FILE_MIME=text/plain" "" \
    'grep -qx "xclip -selection clipboard -i $wt/files/note.txt" $S/xclip && grep -q "Text copied: note.txt" $S/notify'
printf '#!/bin/sh\nexec %s "%s"\n' "$CF" "$wt/files/photo & sun.png" > "$wt/cf-run"; chmod 0755 "$wt/cf-run"
hcase "$wt/cf-run" "picture -> picture" "" "FILE_MIME=image/png" "" \
    'grep -qxF "xclip -selection clipboard -t image/png -i $wt/files/photo & sun.png" $S/xclip && grep -q "Picture copied" $S/notify'
hcase "$CF $wt/files/note.txt $wt/files/My" "several -> paths" "" "" "" \
    '[ "$(cat $S/xclip.in)" = "$wt/files/note.txt
$wt/files/My" ] && grep -q "2 paths copied" $S/notify'
hcase "$CF $wt/files/note.txt" "xclip missing -> notification" "xclip" "FILE_MIME=text/plain" "" 'grep -q "xclip missing" $S/notify'
AO=/usr/local/bin/simpleos-admin-open
printf '#!/bin/sh\nexec %s "%s"\n' "$AO" "$wt/files/My Folder" > "$wt/ao-run"; chmod 0755 "$wt/ao-run"
hcase "$wt/ao-run" "folder -> thunar as root" "" "DISPLAY=:0 XAUTHORITY=/x" "" \
    'grep -qxF "env DISPLAY=:0 XAUTHORITY=/x GTK_THEME=Arc-Dark dbus-run-session $wt/run/thunar $wt/files/My Folder" $S/pkexec && [ ! -s $S/notify ]'
hcase "$AO $wt/files/note.txt" "file -> mousepad as root" "" "DISPLAY=:0 XAUTHORITY=/x" "" \
    'grep -q "dbus-run-session $wt/run/mousepad $wt/files/note.txt\$" $S/pkexec'
hcase "$AO $wt/files/note.txt" "password cancelled -> silent" "" "PKEXEC_RC=126" "" '[ ! -s $S/notify ]'
hcase "$AO $wt/files/note.txt" "not authorized -> notification" "" "PKEXEC_RC=127" "" 'grep -q "not allowed" $S/notify'
hcase "$AO $wt/files/nothing" "missing -> notification" "" "" "" 'grep -q "does not exist" $S/notify && [ ! -e $S/pkexec ]'
hcase "$AO $wt/files/note.txt" "pkexec missing -> notification" "pkexec" "" "" 'grep -q "pkexec missing" $S/notify'
check "package thunar-archive-plugin (Extract Here) not installed" "dpkg-query -W -f='\${Status}' thunar-archive-plugin 2>/dev/null | grep -q 'install ok installed'"
for home in /etc/skel /home/simple; do
    uca=$home/.config/Thunar/uca.xml
    check "Thunar actions: $uca missing or invalid" "python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' '$uca' 2>/dev/null"
    for a in 'simpleos-wallpaper %f' 'simpleos-copy-file %F' 'simpleos-admin-open %f'; do
        check "Thunar action '$a' missing in $home" "grep -qF '<command>/usr/local/bin/$a</command>' '$uca'"
    done
    check "Thunar action 'Open Terminal Here' missing in $home" "grep -qF '<command>kitty --directory %f</command>' '$uca'"
done

# ---- USB popup: "Open" / "Safely remove" (udiskie-umount --detach)
printf '#!/bin/sh\necho "udiskie-umount $*" >> "$WT/umount"\nexit ${UMOUNT_RC:-0}\n' > "$wt/mock/udiskie-umount"
chmod 0755 "$wt/mock/udiskie-umount"
hcase "$USB device_mounted /media/simple/STICK STICK Kingston" "Safely remove" "" "NOTIFY_ACTION=eject USER=simple" "" \
    'grep -q "eject=Safely remove" $S/notify && grep -qx "udiskie-umount --detach /media/simple/STICK" $S/umount && [ ! -e $S/opened ]'
hcase "$USB device_mounted /media/simple/STICK STICK Kingston" "Safely remove: still in use" "" "NOTIFY_ACTION=eject UMOUNT_RC=1 USER=simple" "" \
    'grep -q "still in use" $S/notify'

