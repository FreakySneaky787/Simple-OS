"""Control Center logic, no GTK (#200): Appearance, Power, Notifications, Keyboard, Storage, Password & Security.
The program re-exports every name; the window reaches them as `c.NAME`."""
import os
import re
import subprocess
from pathlib import Path

from simpleos.i18n import _
from simpleos import palette
from simpleos.run import run as cmd


UFW_CONF = Path(os.environ.get("SIMPLEOS_UFW_CONF", "/etc/ufw/ufw.conf"))
PROFILES = [("power-saver", _("Power saver"), _("Longer battery life, a bit slower")),
            ("balanced", _("Balanced"), _("Recommended")),
            ("performance", _("Performance"), _("Fastest – uses more power, fans get louder"))]
ACCENTS = list(palette.ACCENTS)   # /usr/share/simpleos/palette (#207)
SCREEN_OFF = [(0, _("Never")), (5, _("5 minutes")), (10, _("10 minutes")), (15, _("15 minutes")), (30, _("30 minutes")),
              (60, _("1 hour"))]


# ------------------------------------------------------------------ Appearance / Power
def theme_state():
    state = palette.theme_state()   # the one reader (#207)
    return state["mode"], state["accent"]


def current_wallpaper():
    conf = Path.home() / ".config/pcmanfm/default/desktop-items-0.conf"
    try:
        m = re.search(r"^wallpaper=(.+)$", conf.read_text(), re.M)
        return m.group(1) if m else ""
    except OSError:
        return ""


def power_settings():
    """simpleos-power --get once (screen_off, lock, charge_limit) – the Power page asked it three times (#201)"""
    return dict(l.split("=", 1) for l in cmd("simpleos-power", "--get").stdout.splitlines() if "=" in l)


def screen_off(p=None):
    v = (p if p is not None else power_settings()).get("screen_off", "")
    return int(v) if v.isdigit() else 10


def charge_limit(p=None):
    """on | off | unsupported (battery protection via simpleos-power)"""
    return (p if p is not None else power_settings()).get("charge_limit") or "unsupported"


def brightness_get():
    """Screen brightness in % (simpleos-osd), None without a backlight (desktop monitor, VM)"""
    out = cmd("simpleos-osd", "brightness", "get").stdout.strip()
    return int(out) if out.isdigit() else None


def lock_idle(p=None):
    """True if the screen locks when it turns off (simpleos-power --lock; "lock=" of --get)"""
    return (p if p is not None else power_settings()).get("lock", "").strip() != "off"


def power_profile():
    """(current, [available]) via simpleos-power; ("unsupported", []) without power-profiles-daemon"""
    out = cmd("simpleos-power", "--profile").stdout
    cur = (re.search(r"^current=(\S+)", out, re.M) or [None, "unsupported"])[1]
    avail = (re.search(r"^available=(.*)$", out, re.M) or [None, ""])[1].split()
    return cur, avail


def firewall_on():
    """ufw loads its rules at boot only with ENABLED=yes (the file is readable by everyone, ufw status would need root)"""
    try:
        return re.search(r"^ENABLED=yes\s*$", UFW_CONF.read_text(), re.M) is not None
    except OSError:
        return False


def drivers_report():
    import json
    r = cmd("simpleos-drivers", "--json", timeout=30)
    return json.loads(r.stdout) if r.returncode == 0 and r.stdout.strip() else RuntimeError("simpleos-drivers failed")


def keyboard_layouts():
    """[(layout:variant, name)] from simpleos-keyboard-setup --list"""
    out = cmd("simpleos-keyboard-setup", "--list").stdout
    return [tuple(l.split("\t", 1)) for l in out.splitlines() if "\t" in l]


def keyboard_current():
    l, _, v = cmd("simpleos-keyboard-setup", "--status").stdout.rstrip("\n").partition("\t")
    return f"{l or 'us'}:{v}"


def input_status():
    """{touchpad: yes|no, mouse: yes|no, natural, tap, tspeed, mnatural, mspeed} from simpleos-input --status"""
    out = cmd("simpleos-input", "--status").stdout
    return dict(l.split("=", 1) for l in out.splitlines() if "=" in l)


def dnd_on():
    return cmd("simpleos-dnd", "--status").stdout.strip() == "on"


def dnd_no_effects():
    return cmd("simpleos-dnd", "--no-effects", "status").stdout.strip() == "on"


def wallpaper_schedule():
    """simpleos-wallpaper-schedule --status once for the page (#201: twice before, each runs the night light's)"""
    return cmd("simpleos-wallpaper-schedule", "--status").stdout


def dynamic_wallpaper_on(st=None):
    return (st if st is not None else wallpaper_schedule()).split("\n")[0].strip() == "on"


def dynamic_theme_on(st=None):
    return "theme=on" in (st if st is not None else wallpaper_schedule()).split()


def disk_usage(path="/"):
    """(used, total) in bytes"""
    try:
        st = os.statvfs(path)
        total = st.f_blocks * st.f_frsize
        return total - st.f_bavail * st.f_frsize, total
    except OSError:
        return 0, 0


def human(n):
    for unit in ("B", "kB", "MB", "GB", "TB"):
        if n < 1000 or unit == "TB":
            return f"{n:.0f} {unit}" if unit == "B" else f"{n:.1f} {unit}"
        n /= 1000


def battery_text():
    if cmd("simpleos-battery", "--present").returncode != 0:
        return ""
    ps = os.environ.get("SIMPLEOS_POWER_SUPPLY", "/sys/class/power_supply")
    for bat in sorted(Path(ps).glob("BAT*")):
        try:
            cap = (bat / "capacity").read_text().strip()
            status = (bat / "status").read_text().strip()
            shown = {"Charging": _("Charging"), "Discharging": _("On battery"), "Full": _("Full"),
                     "Not charging": _("Plugged in")}.get(status, status)
            return f"{cap}% · {shown}"
        except OSError:
            continue
    return ""


POWERMENU = "/usr/local/bin/simpleos-powermenu"


def power_action(what):
    """Lock, sleep, restart, shut down through the power menu and all of its checks (#220): the installer still
    running, others signed in, no lock in Live mode; it asks and reports errors itself. False: it could not start."""
    try:
        subprocess.Popen([POWERMENU, "--run", what], start_new_session=True, stdin=subprocess.DEVNULL,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return True
    except OSError:
        return False
