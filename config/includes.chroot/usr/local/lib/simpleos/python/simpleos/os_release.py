"""What os-release says: the version of Simple OS and the Debian underneath (Control Center, What's New)."""
import os
import re
from pathlib import Path


def _value(key):
    """One value of os-release without quotes, "" if unknown; SIMPLEOS_OS_RELEASE = another file (tests)"""
    for f in (os.environ.get("SIMPLEOS_OS_RELEASE", "/etc/os-release"), "/usr/lib/os-release"):
        try:
            m = re.search(rf'^{key}="?([^"\n]*)"?$', Path(f).read_text(), re.M)
            if m:
                return m.group(1)
        except OSError:
            continue
    return ""


def version():
    """Simple OS version ("1.0.5")"""
    return _value("VERSION_ID")


def debian():
    """The Debian underneath: ("13", "trixie"). The number is "" where Debian has none yet (testing: "forky/sid");
    SIMPLEOS_DEBIAN_VERSION = another file (tests)"""
    try:
        number = re.match(r"\d*", Path(os.environ.get("SIMPLEOS_DEBIAN_VERSION", "/etc/debian_version")).read_text()).group()
    except OSError:
        number = ""
    return number, _value("VERSION_CODENAME")
