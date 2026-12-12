"""The Simple OS version from os-release (shown by the Control Center and What's New)."""
import os
import re
from pathlib import Path


def version():
    """Simple OS version from os-release ("1.0.5"), "" if unknown; SIMPLEOS_OS_RELEASE = another file (tests)"""
    for f in (os.environ.get("SIMPLEOS_OS_RELEASE", "/etc/os-release"), "/usr/lib/os-release"):
        try:
            m = re.search(r'^VERSION_ID="?([^"\n]*)"?$', Path(f).read_text(), re.M)
            if m:
                return m.group(1)
        except OSError:
            continue
    return ""
