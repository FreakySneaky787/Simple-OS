"""Programs' .desktop files: where they are and what they say (#198)."""
import os
from pathlib import Path


def app_dirs():
    """applications folders in XDG order (the user's own first), Flatpak's exports always included – also when
    XDG_DATA_DIRS lacks them (/etc/profile.d/flatpak.sh puts them in front, then their place stays)."""
    home = os.environ.get("XDG_DATA_HOME") or str(Path.home() / ".local/share")
    dirs = [home] + (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")
    dirs += [home + "/flatpak/exports/share", "/var/lib/flatpak/exports/share"]
    return [Path(d) / "applications" for d in dict.fromkeys(dirs) if d]


def read_desktop(path, localized=False):
    """Keys of the [Desktop Entry] group ({} if unreadable; the first line of a key counts).
    localized: Name, GenericName, Comment and Keywords in the language of $LANG if the file has it."""
    entry, inside = {}, False
    try:
        lines = Path(path).read_text(encoding="utf-8", errors="replace").splitlines()
    except OSError:
        return {}
    for line in lines:
        line = line.strip()
        if line.startswith("["):
            inside = line == "[Desktop Entry]"
        elif inside and "=" in line and not line.startswith("#"):
            k, _, v = line.partition("=")
            entry.setdefault(k.strip(), v.strip())
    if localized:
        lang = (os.environ.get("LANG") or "").split(".")[0].split("@")[0]
        for key in ("Name", "GenericName", "Comment", "Keywords"):
            for variant in (f"{key}[{lang}]", f"{key}[{lang.split('_')[0]}]"):
                if lang and variant in entry:
                    entry[key] = entry[variant]
                    break
    return entry
