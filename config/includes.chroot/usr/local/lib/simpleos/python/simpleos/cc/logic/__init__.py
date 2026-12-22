"""The Control Center's logic, without GTK (#200): tool calls, settings files, lists – one module per area.
bin/simpleos-control-center re-exports every name (the window and the verify hook use them as c.NAME); a test that
replaces a constant sets it on the module that uses it (c.region.LOCALE_FILE = …)."""
import subprocess

from simpleos.run import c_run

HELPER = "/usr/local/sbin/simpleos-system-setup"


def spawn(*args):
    try:
        subprocess.Popen(list(args), start_new_session=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        return True
    except OSError:
        return False


def _c(*args):
    """A command in the C locale (output parsed in English)"""
    return c_run(*args)
