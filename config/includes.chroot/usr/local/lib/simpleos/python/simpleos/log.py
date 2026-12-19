"""Log files of the Python tools (#198): $XDG_CACHE_HOME/<name>.log, else ~/.cache/<name>.log – the place the
"Details: ~/.cache/…" texts name. Never an exception: a log that cannot be written is skipped."""
import os
from pathlib import Path


def cache_dir(home=None):
    """home: a test home folder – then XDG_CACHE_HOME does not count"""
    if home is None and os.environ.get("XDG_CACHE_HOME"):
        return Path(os.environ["XDG_CACHE_HOME"])
    return Path(home or Path.home()) / ".cache"


def log_path(name, home=None):
    """name without .log, e.g. "simpleos-drivers" """
    return cache_dir(home) / f"{name}.log"


def log(name, text, prefix="", home=None):
    """Append one line (prefix + text) to the tool's log"""
    try:
        path = log_path(name, home)
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("a") as f:
            f.write(prefix + text.rstrip() + "\n")
    except OSError:
        pass
