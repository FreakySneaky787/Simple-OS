"""The apps and components Simple OS offers, and whether they are installed (#207).

/usr/share/simpleos/components is the one list (Software Center, Setup Wizard, SOS Bridge, office menu): read() gives
its rows, catalog() the Software Center's entries, native() SOS Bridge's installer patterns, NEEDS the Setup Wizard's
optional components. Their names and descriptions are here (TEXTS), marked for translation.

Is it installed? One rule for the Setup Wizard and the Software Center: the packages and Flatpak apps.

The wizard looked for files (steam.desktop or /usr/games/steam, gcc plus VSCodium's launcher, Bottles' exported
launcher), the Software Center asked dpkg and Flatpak – a gcc that came with something else made "Developer Tools"
installed in one and not in the other. NEEDS: "pkg+pkg2+flatpak:ID" – all of them must be there (Developer Tools are
only installed with VSCodium too: its download can fail while build-essential is already in place, #153 review)."""

import os
import shutil

from simpleos.i18n import _, N_
from simpleos.run import run

LIST = os.environ.get("SIMPLEOS_COMPONENTS", "/usr/share/simpleos/components")
FIELDS = ("key", "category", "kind", "id", "needs", "helper", "launch", "desktop", "wizard", "program", "windows")


def read(path=None):
    """The list's rows as dicts (FIELDS; "-" becomes ""); [] without the file (Simple OS incomplete)"""
    rows = []
    try:
        with open(path or LIST, encoding="utf-8") as f:
            for line in f:
                fields = line.rstrip("\n").split("\t")
                if line.startswith("#") or len(fields) != len(FIELDS):
                    continue
                rows.append({k: ("" if v == "-" else v) for k, v in zip(FIELDS, fields)})
    except OSError:
        pass
    return rows


ROWS = read()
BY_KEY = {r["key"]: r for r in ROWS}
# Names and descriptions in the Software Center (translated where shown; brand names stay as they are)
TEXTS = {
    "steam": (N_("Gaming Support"), N_("Steam, Lutris, MangoHud and game controllers – thousands of games")),
    "libreoffice": ("LibreOffice", N_("Documents, spreadsheets and presentations")),
    "discord": ("Discord", N_("Voice, video and text chat")),
    "spotify": ("Spotify", N_("Music and podcasts")),
    "vlc": ("VLC", N_("Plays almost every video and audio file")),
    "onlyoffice": ("ONLYOFFICE", N_("Office suite that looks like Microsoft Office")),
    "thunderbird": ("Thunderbird", N_("Email and calendar")),
    "telegram": ("Telegram", N_("Messenger")),
    "signal": ("Signal", N_("Private messenger")),
    "zoom": ("Zoom", N_("Video meetings")),
    "gimp": ("GIMP", N_("Edit photos and images")),
    "krita": ("Krita", N_("Digital painting")),
    "inkscape": ("Inkscape", N_("Vector graphics")),
    "obs": ("OBS Studio", N_("Record and stream your screen")),
    "kdenlive": ("Kdenlive", N_("Video editor")),
    "audacity": ("Audacity", N_("Record and edit audio")),
    "handbrake": ("HandBrake", N_("Convert videos to other formats")),
    "anki": ("Anki", N_("Learn with flashcards")),
    "calibre": ("Calibre", N_("Manage and convert e-books")),
    "geogebra": ("GeoGebra", N_("Math: graphs, geometry and calculations")),
    "filezilla": ("FileZilla", N_("Transfer files to a server (FTP, SFTP)")),
    "heroic": ("Heroic Games Launcher", N_("Epic Games, GOG and Amazon games")),
    "prism": ("Prism Launcher", N_("Minecraft launcher")),
    "bottles": ("SOS Bridge", N_("Run many Windows programs (Bottles and Wine) – double-click a .exe")),
    "devtools": (N_("Developer Tools"), N_("Git, compilers, Python tools and the VSCodium code editor")),
    "vscode": ("Visual Studio Code", N_("Code editor")),
    "bitwarden": ("Bitwarden", N_("Password manager")),
    "kodi": ("Kodi", N_("Media center for TV and movies")),
}
# The optional components (#126) the wizard offers and the Software Center lists: what each one is
NEEDS = {r["wizard"]: r["needs"] for r in ROWS if r["wizard"]}


def name(key):
    """An app's name in the system language"""
    return _(TEXTS[key][0]) if key in TEXTS else key


def wizard_row(component):
    """The row of a Setup Wizard component key (gaming, bridge, devtools)"""
    return next(r for r in ROWS if r["wizard"] == component)


def catalog():
    """The Software Center's entries: (key, name, description, category, id, kind, install) – install is the
    Flatpak ID, or for "system" "HELPER-ARGS|NEEDS|LAUNCH" (what simpleos-software-center parses)"""
    out = []
    for r in ROWS:
        title, desc = TEXTS.get(r["key"], (r["key"], ""))
        spec = r["id"] if r["kind"] == "flatpak" else f'{r["helper"]}|{r["needs"]}|{r["launch"]}'
        out.append((r["key"], _(title), _(desc), r["category"], r["id"], r["kind"], spec))
    return out


def native():
    """SOS Bridge (#85): [(installer file name pattern, program name, key)] – a Windows installer of these points to
    the Software Center's version"""
    return [(r["windows"], r["program"], r["key"]) for r in ROWS if r["windows"]]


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
