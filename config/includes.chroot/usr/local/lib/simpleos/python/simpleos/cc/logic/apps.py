"""Control Center logic, no GTK (#200): Apps: default apps, startup apps.
The program re-exports every name; the window reaches them as `c.NAME`."""
import os
import re
import shutil
from pathlib import Path

from simpleos.i18n import _
from simpleos.desktop import app_dirs, read_desktop
from simpleos import defaults
from simpleos.defaults import user_defaults_list, user_mimeapps


# ------------------------------------------------------------------ Apps: default apps, startup apps
def _true(entry, key):
    return entry.get(key, "").lower() == "true"


def installed_apps():
    """{desktop id: entry} – the first file of an id counts (a user copy hides the system one)"""
    apps = {}
    for d in app_dirs():
        for f in sorted(d.glob("*.desktop")) if d.is_dir() else []:
            if f.name in apps:
                continue
            e = read_desktop(f, localized=True)
            if e.get("TryExec") and not shutil.which(e["TryExec"]):
                e["Hidden"] = "true"
            apps[f.name] = e
    return {k: e for k, e in apps.items() if e.get("Type") == "Application" and not _true(e, "Hidden")}


def mime_types(entry):
    return [m for m in entry.get("MimeType", "").split(";") if m]


# Office files (#75): no common prefix – the family is listed. Only the apps that can open the main type are offered.
OOXML = "application/vnd.openxmlformats-officedocument."
DOCUMENTS = ("application/vnd.oasis.opendocument.text", "application/vnd.oasis.opendocument.text-template",
             OOXML + "wordprocessingml.document", OOXML + "wordprocessingml.template", "application/msword",
             "application/vnd.ms-word.document.macroEnabled.12", "application/vnd.ms-word.template.macroEnabled.12",
             "application/rtf", "text/rtf")
SPREADSHEETS = ("application/vnd.oasis.opendocument.spreadsheet", "application/vnd.oasis.opendocument.spreadsheet-template",
                OOXML + "spreadsheetml.sheet", OOXML + "spreadsheetml.template", "application/vnd.ms-excel",
                "application/vnd.ms-excel.sheet.macroEnabled.12", "application/vnd.ms-excel.sheet.binary.macroEnabled.12",
                "text/csv")
PRESENTATIONS = ("application/vnd.oasis.opendocument.presentation",
                 "application/vnd.oasis.opendocument.presentation-template", OOXML + "presentationml.presentation",
                 OOXML + "presentationml.slideshow", OOXML + "presentationml.template", "application/vnd.ms-powerpoint",
                 "application/vnd.ms-powerpoint.presentation.macroEnabled.12")
# (key, title, subtitle, main type, family: a prefix ("image/") or a tuple of types – the whole family follows the choice;
# "" = the types Simple OS opens with the same app as the main type)
DEFAULT_APPS = [("browser", _("Web browser"), _("Links and web pages"), "x-scheme-handler/https", ""),
                ("mail", _("Email"), _("Opens “send an email” links"), "x-scheme-handler/mailto", ""),
                ("pdf", _("PDF documents"), None, "application/pdf", ""),
                ("image", _("Pictures"), None, "image/jpeg", "image/"),
                ("audio", _("Music"), None, "audio/mpeg", "audio/"),
                ("video", _("Videos"), None, "video/mp4", "video/"),
                ("text", _("Text files"), None, "text/plain", ""),
                ("documents", _("Documents"), _("Word and Writer files (.docx, .odt, .doc …)"), OOXML + "wordprocessingml.document",
                 DOCUMENTS),
                ("spreadsheets", _("Spreadsheets"), _("Excel and Calc files (.xlsx, .ods, .csv …)"), OOXML + "spreadsheetml.sheet",
                 SPREADSHEETS),
                ("presentations", _("Presentations"), _("PowerPoint and Impress files (.pptx, .odp …)"),
                 OOXML + "presentationml.presentation", PRESENTATIONS)]
SYSTEM_MIMEAPPS = os.environ.get("SIMPLEOS_SYSTEM_MIMEAPPS", "/etc/xdg/mimeapps.list")
CHOOSE = "simpleos-choose"   # combo id of "Choose an app…" (desktop ids end in .desktop)


_DEFAULTS = {}


def read_defaults(path):
    """{mime: desktop id} of the [Default Applications] group of a mimeapps.list/defaults.list. Read again only when
    the file changed (#201: the Apps page read the three files once per group, ~30 reads per visit)"""
    try:
        st = os.stat(path)
    except OSError:
        return {}
    key = (str(path), st.st_mtime_ns, st.st_size)
    if key not in _DEFAULTS:
        _DEFAULTS[key] = _parse_defaults(path)
    return dict(_DEFAULTS[key])


def _parse_defaults(path):
    result, inside = {}, False
    try:
        lines = Path(path).read_text(errors="replace").splitlines()
    except OSError:
        return {}
    for line in lines:
        line = line.strip()
        if line.startswith("["):
            inside = line == "[Default Applications]"
        elif inside and "=" in line and not line.startswith("#"):
            k, _, v = line.partition("=")
            ids = [i for i in v.split(";") if i.strip()]
            if ids:
                result.setdefault(k.strip(), ids[0].strip())
    return result


def current_default(mime, apps):
    """The app double click / xdg-open uses now: your choice, else Simple OS's – only an installed one"""
    for src in (user_mimeapps(), user_defaults_list(), Path(SYSTEM_MIMEAPPS)):
        app = read_defaults(src).get(mime)
        if app in apps:
            return app
    return ""


def family(group, app_id, apps):
    """Types the choice of APP_ID for GROUP (row of DEFAULT_APPS) is set for: the main type and its relatives
    (listed, same prefix, or the ones Simple OS opens with the same app) that the app can open"""
    _key, _t, _s, main, prefix = group
    system = read_defaults(SYSTEM_MIMEAPPS)
    can = set(mime_types(apps.get(app_id, {})))
    if isinstance(prefix, tuple):
        want = set(prefix) | {main}
    elif prefix:
        want = {m for m in list(system) + list(can) if m.startswith(prefix)}
    else:
        want = {m for m, a in system.items() if a == system.get(main)} | {main}
        if main.startswith("x-scheme-handler/http"):
            want |= {"x-scheme-handler/http", "x-scheme-handler/https", "text/html", "application/xhtml+xml"}
    return sorted(m for m in want if m in can or m == main)


def candidates(group, apps):
    """[(desktop id, name)] that can open the main type of GROUP, sorted by name"""
    main = group[3]
    found = [(i, e.get("Name") or i[:-8]) for i, e in apps.items()
             if main in mime_types(e) and not _true(e, "NoDisplay")]
    if group[0] == "browser":   # browsers that leave out the https scheme in MimeType – a browser takes a link (%u/%U);
        # without that it is a helper in the same category ("Tor Browser Launcher Settings"), and links would open it
        found += [(i, e.get("Name") or i[:-8]) for i, e in apps.items() if "WebBrowser" in e.get("Categories", "")
                  and not _true(e, "NoDisplay") and main not in mime_types(e) and re.search(r"%[uU]", e.get("Exec", ""))]
    return sorted(found, key=lambda x: x[1].lower())


def set_default(group, app_id, apps):
    """Make APP_ID the default for GROUP (its family of types): simpleos.defaults, the one writer (#207)"""
    return defaults.set_default(app_id, family(group, app_id, apps))


# Autostart entries Simple OS starts or switches off itself (~/.config/openbox/autostart, /etc/skel overrides) – not
# shown: switching them here would start them twice or break the desktop
AUTOSTART_OWN = {"blueman.desktop", "calamares-desktop-icon.desktop", "nm-applet.desktop", "spice-vdagent.desktop",
                 "xdg-user-dirs.desktop", "xfce4-power-manager.desktop", "lxpolkit.desktop",
                 "simpleos-keyring.desktop", "simpleos-windows-app.desktop"}


def autostart_dirs():
    """(user folder, [system folders]) – XDG autostart, read by openbox-xdg-autostart at sign-in"""
    user = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "autostart"
    system = [Path(d) / "autostart" for d in (os.environ.get("XDG_CONFIG_DIRS") or "/etc/xdg").split(":") if d]
    return user, system


def startup_apps():
    """[(id, name, comment, enabled, own)] – own: only in your autostart folder (can be removed)"""
    user, system = autostart_dirs()
    ids = {}
    for d in [user] + system:
        for f in sorted(d.glob("*.desktop")) if d.is_dir() else []:
            ids.setdefault(f.name, []).append(f)
    result = []
    for i, files in ids.items():
        if i in AUTOSTART_OWN:
            continue
        mine = files[0].parent == user
        entry = read_desktop(files[0], localized=True)
        sys_entry = read_desktop(next((f for f in files if f.parent != user), files[0]), localized=True)
        info = entry if entry.get("Exec") else sys_entry   # a "Hidden=true" override has no Exec of its own
        # openbox-xdg-autostart runs without a desktop name: OnlyShowIn entries (GNOME, MATE …) never start
        if info.get("OnlyShowIn") or not info.get("Exec") or (info.get("TryExec") and not shutil.which(info["TryExec"])):
            continue
        result.append((i, info.get("Name") or i[:-8], info.get("Comment", ""), not _true(entry, "Hidden"),
                       mine and len(files) == 1))
    return sorted(result, key=lambda x: x[1].lower())


def set_startup(app_id, on):
    """Switch an autostart entry on/off for this account (Hidden=true in ~/.config/autostart)"""
    user, system = autostart_dirs()
    mine = user / app_id
    sysfile = next((d / app_id for d in system if (d / app_id).is_file()), None)
    try:
        if mine.is_file() and read_desktop(mine).get("Exec"):
            defaults.set_lines(mine, "[Desktop Entry]", [("Hidden", "false" if on else "true")])
        elif on:
            mine.unlink(missing_ok=True)   # only our override hid the system entry
        elif sysfile:
            user.mkdir(parents=True, exist_ok=True)
            name = read_desktop(sysfile).get("Name", app_id)
            mine.write_text(f"[Desktop Entry]\nType=Application\nName={name}\n"
                            "# Simple OS: switched off in Control Center → Apps\nHidden=true\n")
        return True
    except OSError:
        return False


def autostart_exec(line):
    """An Exec line without file/URL field codes (%U, %f …) and Flatpak's file-forwarding markers (@@u … @@)"""
    line = re.sub(r"\s+@@u?\s+%[fFuU]\s+@@", "", line)
    line = re.sub(r"\s+@@u?\s+@@", "", line)
    line = re.sub(r"\s+%[fFuUdDnNickvm](?=\s|$)", "", line)
    return line.replace("%%", "%").strip()


def add_startup(app_id, apps):
    """Start an installed app at sign-in: a copy of its .desktop file in ~/.config/autostart"""
    user, _s = autostart_dirs()
    src = next((d / app_id for d in app_dirs() if (d / app_id).is_file()), None)
    if not src or app_id not in apps:
        return False
    try:
        user.mkdir(parents=True, exist_ok=True)
        text = re.sub(r"(?m)^(Hidden|NoDisplay|X-GNOME-Autostart-enabled)=.*\n?", "", src.read_text(errors="replace"))
        # openbox-xdg-autostart runs Exec as it is (sh -c): without this, "mousepad %U" would open a file named "%U"
        text = re.sub(r"(?m)^Exec=.*$", lambda m: "Exec=" + autostart_exec(m.group(0)[5:]), text)
        (user / app_id).write_text(text)
        return True
    except OSError:
        return False


def remove_startup(app_id):
    user, _s = autostart_dirs()
    try:
        (user / app_id).unlink(missing_ok=True)
        return True
    except OSError:
        return False


# ================================================================== Window
