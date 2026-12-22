"""The accent colors (#207): /usr/share/simpleos/palette, the one list simpleos-theme reads too.

ACCENTS = {key: (mocha, latte)} in the order the choosers show them. Without the file (Simple OS incomplete): blue only,
so the tools still start. theme_state(): the chosen mode and accent."""

import os

from simpleos.i18n import _, N_

PALETTE = "/usr/share/simpleos/palette"
MODES = ("dark", "light")


def read(path=PALETTE):
    out = {}
    try:
        with open(path) as f:
            for line in f:
                fields = line.split()
                if len(fields) == 3 and not fields[0].startswith("#"):
                    out[fields[0]] = (fields[1], fields[2])
    except OSError:
        pass
    return out or {"peach": ("#fab387", "#fe640b")}


ACCENTS = read()
# the names the choosers show (Setup Wizard, Control Center), English here, translated by name()
NAMES = {"blue": N_("Blue"), "mauve": N_("Mauve"), "pink": N_("Pink"), "green": N_("Green"), "peach": N_("Peach"),
         "teal": N_("Teal")}


def name(key):
    """An accent's name in the system language; a color added to the palette file without a name: its key"""
    return _(NAMES[key]) if key in NAMES else key.capitalize()


def theme_state(path=None):
    """{"mode", "accent"} from ~/.config/simpleos/theme, the file simpleos-theme writes (and sources: KEY=value, maybe
    quoted); dark and peach for what is missing or unknown. The one reader (#207) – the Control Center and the Setup
    Wizard started simpleos-theme --show for it, the progress window read the file its own way."""
    state = {"mode": "dark", "accent": "peach"}
    try:
        with open(path or os.path.join(os.path.expanduser("~"), ".config/simpleos/theme")) as f:
            for line in f:
                key, _, value = line.strip().partition("=")
                value = value.strip("\"'")
                if (key == "mode" and value in MODES) or (key == "accent" and value in ACCENTS):
                    state[key] = value
    except (OSError, UnicodeDecodeError):
        pass
    return state
