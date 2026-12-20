"""Is it installed? (#207) – one rule for the Setup Wizard and the Software Center: the packages and Flatpak apps.

The wizard looked for files (steam.desktop or /usr/games/steam, gcc plus VSCodium's launcher, Bottles' exported
launcher), the Software Center asked dpkg and Flatpak – a gcc that came with something else made "Developer Tools"
installed in one and not in the other. NEEDS: "pkg+pkg2+flatpak:ID" – all of them must be there (Developer Tools are
only installed with VSCodium too: its download can fail while build-essential is already in place, #153 review)."""

import shutil

from simpleos.run import run

# The optional components (#126) the wizard offers and the Software Center lists: what each one is
NEEDS = {
    "gaming": "steam-installer",
    "devtools": "build-essential+flatpak:com.vscodium.codium",
    "bridge": "flatpak:com.usebottles.bottles",
}


def flatpak_installed():
    """{app ID: "system" | "user"} – where the app comes from decides how it is removed (an app installed only for the
    user could not be removed with "--system")"""
    if not shutil.which("flatpak"):
        return {}
    apps = {}
    for line in run("flatpak", "list", "--app", "--columns=application,installation", timeout=30).stdout.splitlines():
        ident, _, where = line.partition("\t")
        if ident.strip() and apps.get(ident.strip()) != "system":
            apps[ident.strip()] = "user" if where.strip() == "user" else "system"
    return apps


def deb_installed(pkg):
    return "install ok installed" in run("dpkg-query", "-W", "-f=${Status}", pkg, timeout=30).stdout


def needs_installed(needs, flatpaks=None):
    """All of NEEDS there? FLATPAKS: flatpak_installed() when already read (asked only when needed)"""
    for need in needs.split("+"):
        if need.startswith("flatpak:"):
            flatpaks = flatpak_installed() if flatpaks is None else flatpaks
            if need[len("flatpak:"):] not in flatpaks:
                return False
        elif not deb_installed(need):
            return False
    return True


def installed(key, flatpaks=None):
    return needs_installed(NEEDS[key], flatpaks)


def state():
    """{key: installed?} for every component, with one Flatpak list"""
    flatpaks = flatpak_installed()
    return {key: installed(key, flatpaks) for key in NEEDS}
