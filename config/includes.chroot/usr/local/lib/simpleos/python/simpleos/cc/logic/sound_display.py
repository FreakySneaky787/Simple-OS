"""Control Center logic, no GTK (#200): Sound (pactl, like simpleos-volume) and Display (through simpleos-display, #211).
The program re-exports every name; the window reaches them as `c.NAME`."""
import re

from simpleos.run import run as cmd
from simpleos.cc.logic import _c


# ------------------------------------------------------------------ Sound (pactl, like simpleos-volume)
def volume(kind="sink"):
    out = _c("pactl", f"get-{kind}-volume", f"@DEFAULT_{kind.upper()}@").stdout
    m = re.search(r"/\s*(\d+)%", out)
    return int(m.group(1)) if m else 0


def muted(kind="sink"):
    return "yes" in _c("pactl", f"get-{kind}-mute", f"@DEFAULT_{kind.upper()}@").stdout


def set_volume(percent, kind="sink"):
    # moving the output slider unmutes (you want to hear it); the microphone stays muted if you muted it
    if kind == "sink":
        _c("pactl", f"set-{kind}-mute", f"@DEFAULT_{kind.upper()}@", "0")
    return _c("pactl", f"set-{kind}-volume", f"@DEFAULT_{kind.upper()}@", f"{int(percent)}%").returncode == 0


def set_mute(on, kind="sink"):
    return _c("pactl", f"set-{kind}-mute", f"@DEFAULT_{kind.upper()}@", "1" if on else "0").returncode == 0


VOLUME = "/usr/local/bin/simpleos-volume"


def outputs():
    """[(sink, port, label, active)] – one entry per available port (headphones only when plugged in). The parser of
    the sound flyout (simpleos-volume --outputs), not a copy of it (#212)."""
    result = []
    for line in cmd(VOLUME, "--outputs").stdout.splitlines():
        f = line.split("\t")
        if len(f) == 4 and f[0]:
            result.append((f[0], f[1], f[2], f[3] == "1"))
    return result


def switch_output(sink, port):
    """Default output + running playback along, like the flyout (False: the device could not be selected)."""
    return cmd(VOLUME, "--switch", sink, port).returncode in (0, 2)


# ------------------------------------------------------------------ Display (through simpleos-display, #211)
# simpleos-display reads xrandr, names the screens, groups the rates and builds the layouts for Super+P and this page
# – one implementation instead of two that drifted apart (#210). The page keeps its dialog (Apply, Keep/Revert).
DISPLAY_TOOL = "/usr/local/bin/simpleos-display"


def screens(status=None):
    """[{name, on, primary, pos, mode, rate, label, modes: [(mode, [rates])]}] – the connected outputs from
    simpleos-display --status; the rates of a resolution are already one per whole Hz."""
    if status is None:
        status = cmd(DISPLAY_TOOL, "--status", timeout=30).stdout
    result = []
    for line in status.splitlines():
        f = line.split("\t")
        if len(f) < 8 or not f[0]:
            continue
        modes = []
        for item in f[7].split():
            mode, _sep, rates = item.partition("=")
            modes.append((mode, [r for r in rates.split(",") if r]))
        result.append({"name": f[0], "on": f[1] == "1", "primary": f[2] == "1", "pos": f[3], "mode": f[4],
                       "rate": f[5], "label": f[6] or f[0], "modes": modes})
    return result


def hz(rate):
    """"60 Hz" for "59.95" – half up like simpleos-display (round() would make 60.5 -> 60)"""
    try:
        return f"{int(float(rate) + 0.5)} Hz"
    except ValueError:
        return rate


def display_args(*args):
    """the xrandr arguments simpleos-display prints for --layout KIND MAIN / --snapshot ([] when it failed)"""
    r = cmd(DISPLAY_TOOL, *args, timeout=30)
    return r.stdout.split() if r.returncode == 0 else []


def layout_args(main, kind):
    """Several screens: dup | right | left | only (main only)."""
    return display_args("--layout", kind, main)


def snapshot():
    """xrandr arguments for the current state (xrandr --current: no probing)"""
    return display_args("--snapshot")


def save_display():
    return cmd(DISPLAY_TOOL, "--save", timeout=30).returncode == 0


SCALES = [("100", "100 %"), ("125", "125 %"), ("150", "150 %"), ("200", "200 %")]


def scale_status():
    """{setting: auto|100|125|150|200, scale: percent in use, recommended: percent} from simpleos-scale --status;
    {} without the tool"""
    out = cmd("simpleos-scale", "--status").stdout
    return dict(l.split("=", 1) for l in out.splitlines() if "=" in l)


def nightlight_status():
    out = cmd("simpleos-nightlight", "--status").stdout.split()
    if len(out) >= 3:
        return out[1], int(out[2]) if out[2].isdigit() else 4000
    return "off", 4000


def display_applied(keep, before):
    """After "Keep these display settings?": save them (keep) or go back to BEFORE (snapshot()'s arguments); either
    way the taskbar keeps the display scale (#41) and the wallpaper is drawn for the new size"""
    if keep:
        save_display()
    elif before:
        cmd("xrandr", *before)
    cmd("simpleos-scale", "--refresh", timeout=30)
    cmd("simpleos-wallpaper", "--redraw", timeout=30)
