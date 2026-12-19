"""The system language file /etc/default/locale (#206; test: SIMPLEOS_LOCALE_FILE) – read like sos_locale_var in
lib/simpleos/i18n.sh: the last line of a key wins (like pam_env), quotes go. Never an exception."""
import os
import re
from pathlib import Path


def default_path():
    return Path(os.environ.get("SIMPLEOS_LOCALE_FILE") or "/etc/default/locale")


def read(path=None):
    """{key: value} of all KEY=value lines; {} if the file cannot be read"""
    vals = {}
    try:
        text = Path(path or default_path()).read_text(errors="replace")
    except OSError:
        return vals
    for line in text.splitlines():
        k, sep, v = line.partition("=")
        if sep and re.fullmatch(r"[A-Z_]+", k.strip()):
            vals[k.strip()] = v.strip().strip("\"'")
    return vals


def value(key, path=None):
    return read(path).get(key, "")
