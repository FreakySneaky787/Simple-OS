"""Live session or installed system? The same rule as /usr/local/bin/simpleos-live --check, without a process (#198).

Kernel parameter boot=live (live-boot) or a mounted live medium. Tests: SIMPLEOS_LIVE=1/0 forces the result,
SIMPLEOS_CMDLINE replaces /proc/cmdline. Read once per process.
"""
import functools
import os
from pathlib import Path


@functools.lru_cache(maxsize=None)
def is_live():
    forced = os.environ.get("SIMPLEOS_LIVE")
    if forced in ("0", "1"):
        return forced == "1"
    try:
        if "boot=live" in Path(os.environ.get("SIMPLEOS_CMDLINE") or "/proc/cmdline").read_text().split():
            return True
    except OSError:
        pass
    return Path("/run/live/medium").is_dir() or Path("/lib/live/mount/medium").is_dir()
