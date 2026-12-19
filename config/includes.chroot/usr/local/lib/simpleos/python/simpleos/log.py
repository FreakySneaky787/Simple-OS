"""Log files of the Python tools (#198): $XDG_CACHE_HOME/<name>.log, else ~/.cache/<name>.log – the place the
"Details: ~/.cache/…" texts name. Never an exception: a log that cannot be written is skipped.
A log over LIMIT keeps only its last TAIL bytes (#244: SOS Bridge appends all of Wine's output, a chatty Windows
program wrote hundreds of MB; the shell tools start a new log over 100 kB, common.sh)."""
import os
from pathlib import Path

LIMIT = 2_000_000
TAIL = 200_000


def cache_dir(home=None):
    """home: a test home folder – then XDG_CACHE_HOME does not count"""
    if home is None and os.environ.get("XDG_CACHE_HOME"):
        return Path(os.environ["XDG_CACHE_HOME"])
    return Path(home or Path.home()) / ".cache"


def log_path(name, home=None):
    """name without .log, e.g. "simpleos-drivers" """
    return cache_dir(home) / f"{name}.log"


def trim(path, limit=LIMIT, tail=TAIL):
    """Cut the log at path down to its last tail bytes when it is bigger than limit (from a line start)"""
    try:
        if path.stat().st_size <= limit:
            return
        with path.open("rb") as f:
            f.seek(-tail, os.SEEK_END)
            kept = f.read()
        kept = kept[kept.find(b"\n") + 1:]
        path.write_bytes(b"[older lines removed]\n" + kept)
    except OSError:
        pass


def log(name, text, prefix="", home=None):
    """Append one line (prefix + text) to the tool's log"""
    try:
        path = log_path(name, home)
        path.parent.mkdir(parents=True, exist_ok=True)
        trim(path)
        with path.open("a") as f:
            f.write(prefix + text.rstrip() + "\n")
    except OSError:
        pass
