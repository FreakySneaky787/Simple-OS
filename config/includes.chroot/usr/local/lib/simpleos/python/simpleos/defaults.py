"""Default apps (#207): the one writer of the user's choice – the Control Center's Default Apps page and the Browser
Selector (through lib/simpleos/set-default) wrote it two ways.

set_default(app_id, types) puts "type=app_id;" under [Default Applications] of ~/.config/mimeapps.list (GIO: Files,
browsers …; xdg-mime/xdg-open read it first) and "type=app_id" of ~/.local/share/applications/defaults.list (the older
file – Debian 12's xdg-utils 1.1.3 reads it only after all mimeapps.list files; written too, so no tool that reads only
that one keeps an old choice). Re-check the second file on Debian 13."""

import os
from pathlib import Path

GROUP = "[Default Applications]"


def user_mimeapps():
    return Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "mimeapps.list"


def user_defaults_list():
    return Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local/share") / "applications/defaults.list"


def set_lines(path, header, pairs):
    """Put "key=value" lines of PAIRS right below group HEADER of an ini-like file (#250: appended at the end they
    landed in whatever group came last); older lines of those keys in the group go, everything else stays"""
    try:
        lines = path.read_text(errors="replace").splitlines()
    except OSError:
        lines = []
    keys = {k for k, _v in pairs}
    out, inside, done = [], False, False
    for line in lines:
        s = line.strip()
        if s.startswith("["):
            inside = s == header
            out.append(line)
            if inside and not done:   # the new lines right below the group header
                out += [f"{k}={v}" for k, v in pairs]
                done = True
        elif not (inside and "=" in s and s.partition("=")[0].strip() in keys):
            out.append(line)
    if not done:
        out += ([""] if out and out[-1].strip() else []) + [header] + [f"{k}={v}" for k, v in pairs]
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + ".simpleos-new")
    tmp.write_text("\n".join(out) + "\n")
    tmp.replace(path)


def set_default(app_id, types):
    """APP_ID the default for every type of TYPES, in both files; False if one could not be written"""
    try:
        set_lines(user_mimeapps(), GROUP, [(m, app_id + ";") for m in types])
        set_lines(user_defaults_list(), GROUP, [(m, app_id) for m in types])
    except OSError:
        return False
    return True
