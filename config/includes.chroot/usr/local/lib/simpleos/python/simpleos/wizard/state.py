"""Setup Wizard – what it offers and what is there, no GTK (#202): the browsers, office suites and optional
components, the system's details, what is installed and chosen now, which helper arguments a choice needs, why an
installation failed."""
import os
import platform
import shutil
import socket
import subprocess
import sys
from pathlib import Path

from simpleos.i18n import _, N_
from simpleos.desktop import app_dirs, read_desktop
from simpleos import failure
from simpleos import palette
from simpleos import components

DRYRUN = os.environ.get("SIMPLEOS_WIZARD_DRYRUN") == "1"
GTK_ACCENT = "/usr/local/lib/simpleos/gtk-accent"
BROWSERS = [
    ("firefox-esr.desktop", "Firefox ESR", _("Preinstalled. Stable and privacy-friendly.")),
    ("chromium.desktop", "Chromium", _("Open-source base of Chrome. Installed from Debian (about 100 MB).")),
    ("net.mullvad.MullvadBrowser.desktop", "Mullvad Browser", _("Built for privacy. Installed from Flathub.")),
]
ACCENTS = [(key, mocha) for key, (mocha, _latte) in palette.ACCENTS.items()]   # /usr/share/simpleos/palette (#207)
# Office: (key, name, description, desktop ID for detection)
OFFICE = [
    ("libreoffice", "LibreOffice", _("The classic: Writer, Calc, Impress and Draw. Installed from Debian."),
     components.BY_KEY.get("libreoffice", {}).get("desktop")),
    ("onlyoffice", "ONLYOFFICE", _("Modern alternative, very compatible with Microsoft Office. Installed from Flathub."),
     components.BY_KEY.get("onlyoffice", {}).get("desktop")),
    ("none", _("Minimal"), _("No office suite. You can install one later from the Software Center."), None),
]
# Optional components (#126): (key, name, description, download, helper argument). All off by default; plain words,
# no package names. The Software Center offers the same bundles under the same names.
def _component(key, desc, size):
    """name and helper argument from the one list (/usr/share/simpleos/components, #207); the wizard's own words"""
    row = next((r for r in components.ROWS if r["wizard"] == key), {})
    return key, components.name(row.get("key", key)), desc, size, row.get("helper") or f"--{key}"


COMPONENTS = [
    _component("bridge", _("Run many Windows programs with Bottles and Wine – no Windows needed."),
               _("about 700 MB download")),
    _component("gaming", _("Steam, Lutris and MangoHud with 32-bit support and game controllers. "
                           "GameMode is already built in."), _("about 1 GB download")),
    _component("devtools", _("Git, compilers, Python tools and the code editor VSCodium."), _("about 800 MB download")),
]
FIREFOX_ID = "firefox-esr.desktop"
HELPER = "/usr/local/sbin/simpleos-system-setup"
OFFICE_MENU = "/usr/local/lib/simpleos/office-menu"
# Step names stay English in STEPS (the code finds pages by them); shown translated: _(name)
STEPS = [N_("Welcome"), N_("Internet"), N_("Browser"), N_("Appearance"), N_("Office"), N_("Extras"), N_("Apps")]
NETWORK_PAGE = STEPS.index("Internet")
EXTRAS_PAGE = STEPS.index("Extras")


# ---------------------------------------------------------------- System info
def read_os_name():
    try:
        for line in Path("/etc/os-release").read_text().splitlines():
            if line.startswith("PRETTY_NAME="):
                return line.split("=", 1)[1].strip('"')
    except OSError:
        pass
    return "Simple OS"


def read_cpu():
    try:
        for line in Path("/proc/cpuinfo").read_text().splitlines():
            if line.startswith("model name"):
                return _('{model} ({threads} threads)').format(model=' '.join(line.split(':', 1)[1].split()),
                                                         threads=os.cpu_count())
    except OSError:
        pass
    return _('{threads} threads').format(threads=os.cpu_count())


def read_memory():
    try:
        for line in Path("/proc/meminfo").read_text().splitlines():
            if line.startswith("MemTotal:"):
                return f"{int(line.split()[1]) / 1024 / 1024:.1f} GiB"
    except OSError:
        pass
    return "unknown"


def read_disk():
    usage = shutil.disk_usage("/")
    gib = 1024 ** 3
    return _('{free:.0f} GiB free of {total:.0f} GiB').format(free=usage.free / gib, total=usage.total / gib)


def system_info():
    return [
        (_("System"), read_os_name()),
        (_("Computer"), socket.gethostname()),
        (_("Kernel"), platform.release()),
        (_("Processor"), read_cpu()),
        (_("Memory"), read_memory()),
        (_("Storage"), read_disk()),
    ]


# ------------------------------------------------------- Current state
def is_installed(desktop_id):
    return any((d / desktop_id).is_file() for d in app_dirs())


def current_browser():
    try:
        out = subprocess.run(["xdg-mime", "query", "default", "x-scheme-handler/https"],
                             capture_output=True, text=True, timeout=5).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        out = ""
    return out or "firefox-esr.desktop"


def browser_options(current):
    """The browsers of the page; a default browser that is not one of them (Brave, Chrome …) comes first and stays
    chosen – the page showed Firefox ESR as chosen instead (#274)"""
    if any(row[0] == current for row in BROWSERS):
        return BROWSERS
    entry = next((e for e in (read_desktop(d / current, localized=True) for d in app_dirs()) if e.get("Name")), {})
    return [(current, entry.get("Name") or current.removesuffix(".desktop"),
             _("Your default browser now. It stays as it is."))] + BROWSERS


def current_theme():
    return palette.theme_state()   # the one reader of ~/.config/simpleos/theme (#207)


def current_office():
    for key, _name, _desc, desktop_id in OFFICE:
        if desktop_id and is_installed(desktop_id):
            return key
    return "none"


def component_installed(key, flatpaks=None):
    """the Software Center's rule (#207): its packages and Flatpak apps (simpleos.components)"""
    return components.installed(key, flatpaks)


def accent_rules(accent, mode):
    """gtk-accent's CSS for the app widgets in that accent and mode ("" for blue on an account that has no other accent,
    without the tool, or on an error)"""
    if not os.access(GTK_ACCENT, os.X_OK) or DRYRUN:
        return ""
    try:
        return subprocess.run([GTK_ACCENT, "--accent", accent, "--mode", mode, "--preview"],
                              capture_output=True, text=True, timeout=10).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def run(cmd, wait=True):
    if DRYRUN:
        print("DRYRUN:", " ".join(cmd), flush=True)
        return
    try:
        if wait:
            subprocess.run(cmd)
        else:
            subprocess.Popen(cmd, start_new_session=True)
    except OSError as err:
        print(f"simpleos-welcome-wizard: {cmd[0]}: {err}", file=sys.stderr)


def failure_text(lines):
    """Error message by the actual cause – before, every error was "Check your internet connection"."""
    why = failure.reason("\n".join(lines))     # the one keyword list (#204)
    again = _(" Run the wizard again from Menu → Help → Setup Wizard.")
    if why == "space":
        return (_("Some software could not be installed: not enough free space. In Live mode, apps are kept in "
                "memory – install Simple OS first.") + again)
    if why == "network":
        return _("Some software could not be installed: no internet connection. Check your network.") + again
    return _("Some software could not be installed (details below).") + again


def removes_firefox(browser, initial_browser):
    """Firefox goes only when another browser was chosen in this run (#250) – not when it already was the default"""
    return browser != FIREFOX_ID and browser != initial_browser and is_installed(FIREFOX_ID)


def system_changes(browser, initial_browser, office, chosen):
    """Arguments for simpleos-system-setup for these choices (chosen = {component key: on}); empty = nothing needs
    root"""
    args = []
    browser_key = {"firefox-esr.desktop": "firefox", "chromium.desktop": "chromium",
                   "net.mullvad.MullvadBrowser.desktop": "mullvad"}.get(browser)
    # Remove Firefox only for Chromium/Mullvad; the helper checks beforehand that the new browser is there
    purge = browser_key in ("chromium", "mullvad") and removes_firefox(browser, initial_browser)
    if browser_key and (purge or not is_installed(browser)):
        args += ["--browser", browser_key]
    if purge:
        args.append("--purge-firefox")
    office_id = dict((k, d) for k, _n, _s, d in OFFICE)[office]
    if office_id and not is_installed(office_id):
        args += ["--office", office]
    have = components.state() if any(chosen.values()) else {}
    for key, _name, _desc, _size, arg in COMPONENTS:
        if chosen.get(key) and not have[key]:
            args.append(arg)
    return args
