"""Control Center logic, no GTK (#200): Language & Region, Date & Time (#42).
The program re-exports every name; the window reaches them as `c.NAME`."""
import os
import re
from pathlib import Path

from simpleos import syslocale
from simpleos.run import run as cmd
from simpleos.cc.logic import _c


# ------------------------------------------------------------------ Language & Region (#42)
LOCALE_FILE = Path(os.environ.get("SIMPLEOS_LOCALE_FILE", "/etc/default/locale"))
SUPPORTED = Path(os.environ.get("SIMPLEOS_SUPPORTED", "/usr/share/i18n/SUPPORTED"))
I18N_LOCALES = Path(os.environ.get("SIMPLEOS_I18N_LOCALES", "/usr/share/i18n/locales"))


def locale_source(loc):
    """de_CH.UTF-8 -> de_CH, ca_ES.UTF-8@valencia -> ca_ES@valencia (the name of glibc's locale source file)"""
    base, _, mod = loc.partition("@")
    return base.partition(".")[0] + (f"@{mod}" if mod else "")


def locale_key(loc):
    """Spellings of one locale compared: de_DE.UTF-8 = de_DE.utf8 (locale -a, older /etc/default/locale files)"""
    base, _, mod = loc.partition("@")
    name, _, cs = base.partition(".")
    return name + "." + re.sub(r"[^a-z0-9]", "", cs.lower()) + (f"@{mod}" if mod else "")


ISO_CODES = Path(os.environ.get("SIMPLEOS_ISO_CODES", "/usr/share/iso-codes/json"))


def iso_names(file, key, codes):
    """{code: English name} from an iso-codes table, without the "(macrolanguage)"-like additions"""
    import json
    try:
        entries = json.loads((ISO_CODES / file).read_text())[key]
    except (OSError, ValueError, KeyError):
        return {}
    names = {}
    for e in entries:
        for c in codes:
            if c in e:
                names.setdefault(e[c], re.sub(r"\s*\(.*\)$", "", e.get("common_name") or e.get("name", "")))
    return names


_LOCALES = {}


def locales():
    """Cached per process (#201: every visit of the page read ~300 glibc locale files and the iso-codes again); the
    key is the files it reads, so a test that points them elsewhere gets its own answer"""
    key = (str(SUPPORTED), str(I18N_LOCALES))
    if key not in _LOCALES:
        _LOCALES[key] = _read_locales()
    return _LOCALES[key]


def _read_locales():
    """{locale: (language, region)} – every UTF-8 locale Debian knows (SUPPORTED). English names from iso-codes ("German",
    "Switzerland"), the language's own name from glibc's locale source (lang_name "Deutsch") after it: "German – Deutsch".
    All locales of one language code share the same language name (one entry in the list, the countries below)."""
    try:
        lines = SUPPORTED.read_text(errors="replace").splitlines()
    except OSError:
        return {}
    langs = iso_names("iso_639-3.json", "639-3", ("alpha_2", "alpha_3"))
    langs.update({"el": "Greek"})
    countries = iso_names("iso_3166-1.json", "3166-1", ("alpha_2",))
    found, native = [], {}
    for line in lines:
        parts = line.split()
        if len(parts) != 2 or parts[1] != "UTF-8" or "_" not in parts[0]:
            continue
        src = locale_source(parts[0])
        info = {}
        try:
            with open(I18N_LOCALES / src, errors="replace") as fh:
                for l in fh:
                    m = re.match(r'\s*(language|territory|lang_name)\s+"([^"]*)"', l)
                    if m:
                        info.setdefault(m.group(1), re.sub(r"<U([0-9A-Fa-f]{4,8})>",
                                                           lambda u: chr(int(u.group(1), 16)), m.group(2)))
        except OSError:
            pass
        code, _, mod = src.partition("@")
        lang, _, cc = code.partition("_")
        if info.get("lang_name"):
            native.setdefault(lang, info["lang_name"])
        region = countries.get(cc) or info.get("territory") or cc
        found.append((parts[0], lang, info.get("language"), f"{region} ({mod.capitalize()})" if mod else region))
    result = {}
    for loc, lang, glibc_name, region in found:
        name = langs.get(lang) or glibc_name or lang
        own = native.get(lang, "")
        result[loc] = (f"{name} – {own}" if own and own.lower() != name.lower() else name, region)
    return result


def system_locale():
    """(language, formats) of the system (/etc/default/locale): LANG and LC_TIME (the installer and the helper write
    all format variables alike); nothing set -> en_US.UTF-8 like the image"""
    vals = syslocale.read(LOCALE_FILE)
    lang = vals.get("LANG") or "en_US.UTF-8"
    return lang, vals.get("LC_TIME") or lang


def format_example(loc):
    """"Thursday, 29 October 2026 · 1,234.56 · €12.50" in the formats of loc; "" if it is not generated (locale -a)"""
    if locale_key(loc) not in {locale_key(l.strip()) for l in cmd("locale", "-a").stdout.splitlines()}:
        return ""
    env = dict(os.environ, LC_ALL=loc)
    full = re.search(r"^full=(.*)$", cmd("/usr/local/lib/simpleos/date-formats", env=env).stdout, re.M)
    date = cmd("date", "+" + (full.group(1) if full else "%x"), env=env).stdout.strip()
    k = dict(re.findall(r'^(\w+)="?(.*?)"?$', cmd("locale", "-k", "LC_NUMERIC", "LC_MONETARY", env=env).stdout, re.M))
    number = f"1{k.get('thousands_sep', '')}234{k.get('decimal_point', '.')}56"
    digits = int(k.get("frac_digits", "2")) if k.get("frac_digits", "2").isdigit() else 2
    amount = f"1{k.get('mon_thousands_sep', '')}234" + (f"{k.get('mon_decimal_point', '.')}{'50'[:digits]:0<{digits}}"
                                                        if 0 < digits < 9 else "")
    sym, space = k.get("currency_symbol", ""), " " if k.get("p_sep_by_space") == "1" else ""
    money = f"{sym}{space}{amount}" if k.get("p_cs_precedes", "1") == "1" else f"{amount}{space}{sym}"
    return " · ".join(x for x in (date, number, money if sym else "") if x)


def locale_args(lang, fmt, names):
    """The helper's arguments for language LANG and formats FMT. It only takes Debian's own spelling (SUPPORTED:
    "de_DE.UTF-8", one of NAMES); LANG/LC_TIME of an edited or old /etc/default/locale may read "de_DE.utf8" or
    "C.UTF-8" – a formats-only change then failed (#116). Unknown -> en_US.UTF-8"""
    def known(loc):
        return next((k for k in names if locale_key(k) == locale_key(loc)), "en_US.UTF-8")
    lang, fmt = known(lang), known(fmt)
    return ["--locale", lang] + (["--formats", fmt] if locale_key(fmt) != locale_key(lang) else [])


def clock_show():
    """timedatectl show once for the page (#201: two calls before) – with the hardware clock's LocalRTC"""
    out = _c("timedatectl", "show", "-p", "Timezone", "-p", "NTP", "-p", "CanNTP", "-p", "NTPSynchronized",
             "-p", "LocalRTC").stdout
    return dict(l.split("=", 1) for l in out.splitlines() if "=" in l)


def clock_info(d=None):
    """(time zone, automatic time on, can use NTP, clock synchronized) via timedatectl"""
    d = d if d is not None else clock_show()
    return d.get("Timezone", ""), d.get("NTP") == "yes", d.get("CanNTP", "yes") == "yes", d.get("NTPSynchronized") == "yes"


GRUB_CFG = os.environ.get("SIMPLEOS_GRUB_CFG", "/boot/grub/grub.cfg")


EFIVARS = os.environ.get("SIMPLEOS_EFIVARS", "/sys/firmware/efi/efivars")


def windows_present():
    """A dual-boot computer with Windows – found without root: GRUB's menu is often readable by root only (the
    installer writes it with mode 0600), so also the UEFI boot entries (efivars can be read by everyone) and, for
    BIOS computers, an NTFS partition on an internal disk (USB drives do not count)"""
    try:
        if "--class windows" in Path(GRUB_CFG).read_text(errors="replace"):
            return True
    except OSError:
        pass
    wbm = "Windows Boot Manager".encode("utf-16-le")
    for f in Path(EFIVARS).glob("Boot[0-9A-F][0-9A-F][0-9A-F][0-9A-F]-8be4df61-93ca-11d2-aa0d-00e098032b8c"):
        try:
            if wbm in f.read_bytes():
                return True
        except OSError:
            continue
    import json
    try:
        disks = json.loads(cmd("lsblk", "-J", "-o", "NAME,FSTYPE,RM,TRAN,TYPE").stdout or "{}").get("blockdevices", [])
    except ValueError:
        return False

    def internal(d):
        return d.get("type") == "disk" and str(d.get("rm")).lower() not in ("1", "true") and d.get("tran") != "usb"
    return any(c.get("fstype") == "ntfs" for d in disks if internal(d) for c in d.get("children") or [])


def local_rtc(d=None):
    """True if the hardware clock runs in local time (like Windows) instead of UTC"""
    return (d if d is not None else clock_show()).get("LocalRTC", "").strip() == "yes"


def timedatectl_cancelled(res):
    """timedatectl after a cancelled password dialog: exit 1, "Access denied" (not pkexec's 126/127)"""
    return getattr(res, "returncode", 1) != 0 and "Access denied" in (getattr(res, "stderr", "") or "")


def timezones():
    return [z.strip() for z in _c("timedatectl", "list-timezones").stdout.splitlines() if z.strip()]
