"""Control Center logic, no GTK (#200): Users (#68).
The program re-exports every name; the window reaches them as `c.NAME`."""
import os
import re
from pathlib import Path

from simpleos.i18n import _


# ------------------------------------------------------------------ Users (#68)
USERS_HELPER = "/usr/local/sbin/simpleos-users-helper"
USERS_ETC = Path(os.environ.get("SIMPLEOS_USERS_ETC", "/etc"))
AS_ICONS = Path(os.environ.get("SIMPLEOS_AS_ICONS", "/var/lib/AccountsService/icons"))


def _login_defs():
    lo, hi = 1000, 60000
    try:
        for line in (USERS_ETC / "login.defs").read_text().splitlines():
            parts = line.split()
            if len(parts) >= 2 and parts[0] == "UID_MIN" and parts[1].isdigit():
                lo = int(parts[1])
            if len(parts) >= 2 and parts[0] == "UID_MAX" and parts[1].isdigit():
                hi = int(parts[1])
    except OSError:
        pass
    return lo, hi


def users_list():
    """People's accounts (like simpleos-users-helper): [{name, full, uid, home, admin}], sorted by full name"""
    lo, hi = _login_defs()
    try:
        admins = set()
        for line in (USERS_ETC / "group").read_text().splitlines():
            f = line.split(":")
            if len(f) >= 4 and f[0] == "sudo":
                admins = set(filter(None, f[3].split(",")))
        out = []
        for line in (USERS_ETC / "passwd").read_text().splitlines():
            f = line.split(":")
            if len(f) < 7 or not f[2].isdigit() or not lo <= int(f[2]) <= hi:
                continue
            if f[6].endswith(("nologin", "false")):
                continue
            out.append({"name": f[0], "full": f[4].split(",")[0].strip() or f[0], "uid": int(f[2]), "home": f[5],
                        "admin": f[0] in admins})
    except OSError:
        return []
    return sorted(out, key=lambda u: u["full"].lower())


def autologin_user():
    """Who signs in automatically (the last file LightDM reads wins: lightdm.conf.d in order, then lightdm.conf)"""
    files = sorted((USERS_ETC / "lightdm/lightdm.conf.d").glob("*.conf")) + [USERS_ETC / "lightdm/lightdm.conf"]
    who = ""
    for f in files:
        try:
            for line in f.read_text().splitlines():
                m = re.match(r"\s*autologin-user\s*=\s*(\S*)\s*$", line)
                if m:
                    who = m.group(1)
        except OSError:
            continue
    return who


_TRANSLIT = {"ä": "ae", "ö": "oe", "ü": "ue", "ß": "ss", "é": "e", "è": "e", "ê": "e", "à": "a", "á": "a", "â": "a",
             "ç": "c", "ñ": "n", "ó": "o", "ò": "o", "ô": "o", "í": "i", "ì": "i", "ú": "u", "ù": "u", "ø": "o",
             "å": "a", "æ": "ae", "œ": "oe"}


def suggest_username(full, taken=()):
    """'Anna Müller' -> 'anna'; taken -> 'anna2' … (small letters, digits, - and _, starts with a letter)"""
    first = (full.strip().split() or [""])[0].lower()
    base = re.sub(r"[^a-z0-9_-]", "", "".join(_TRANSLIT.get(c, c) for c in first))
    base = re.sub(r"^[^a-z]+", "", base)[:28] or "user"
    name, n = base, 2
    while name in taken:
        name, n = f"{base}{n}", n + 1
    return name


def valid_username(name):
    return bool(re.fullmatch(r"[a-z][a-z0-9_-]{0,31}", name))


def valid_fullname(full):
    return bool(full.strip()) and len(full) <= 80 and not re.search(r"[:,=\x00-\x1f\x7f]", full)


def user_picture(user):
    """Account picture: AccountsService's copy, else the account's own ~/.face (only readable for its owner)"""
    for p in (AS_ICONS / user["name"], Path(user["home"]) / ".face"):
        try:
            if p.is_file() and os.access(p, os.R_OK) and p.stat().st_size > 0:
                return str(p)
        except OSError:
            continue
    return None


def password_message(output):
    """passwd's answer in plain words"""
    text = output.lower()
    if "authentication token manipulation" in text or "authentication failure" in text:
        return _("The current password is wrong.")
    if "too short" in text or "shorter than" in text or "longer password" in text:
        return _("The new password is too short – please use at least 8 characters.")
    if ("too simple" in text or "bad password" in text or "palindrome" in text or "too similar" in text
            or "unchanged" in text or "has not been changed" in text):
        return _("The new password is too simple or too close to the old one – please choose another one.")
    if "do not match" in text or "don't match" in text:
        return _("The two new passwords don't match.")
    return _("The password could not be changed.")


def change_own_password(old, new, timeout=30):
    """passwd in a pseudo terminal (it asks for the current password itself): (ok, message)"""
    import pty
    import select
    import time
    try:
        pid, fd = pty.fork()
    except OSError as err:
        return False, str(err)
    if pid == 0:   # child: English prompts and messages
        os.environ.update(LC_ALL="C", LANG="C")
        try:
            os.execvp("passwd", ["passwd"])
        finally:
            os._exit(127)
    # Answered by the text of each question, not by counting them (#234): for an account without a password passwd
    # does not ask for the current one – the old password went in as the new one. English prompts (LC_ALL=C):
    # "Current password:", "New password:", "Retype new password:"
    out, done_to, new_asked, retyped = b"", 0, 0, False
    end = time.monotonic() + timeout
    while time.monotonic() < end:
        ready, _w, _x = select.select([fd], [], [], 0.5)
        if fd not in ready:
            continue
        try:
            data = os.read(fd, 4096)
        except OSError:
            break
        if not data:
            break
        out += data
        stop = False
        while True:
            i = out.lower().find(b"password:", done_to)
            if i < 0:
                break
            prompt = out[out.rfind(b"\n", 0, i) + 1:i].lower()
            done_to = i + len(b"password:")
            if b"retype" in prompt or b"again" in prompt or b"re-enter" in prompt:
                answer, retyped = new, True
            elif b"new" in prompt:
                # a second "New password:" after the repeat: PAM refused the new password (too short, too simple …)
                # and asks again – stop now instead of leaving the window on "Changing the password …" until the timeout
                if new_asked and retyped:
                    stop = True
                    break
                answer, new_asked = new, new_asked + 1
            else:
                answer = old
            os.write(fd, answer.encode() + b"\n")
        if stop:
            break
    try:
        os.close(fd)
    except OSError:
        pass
    try:
        _p, status = os.waitpid(pid, 0)
    except ChildProcessError:
        status = 1
    text = out.decode(errors="replace")
    ok = os.WIFEXITED(status) and os.WEXITSTATUS(status) == 0
    return ok, "" if ok else password_message(text)


def accounts_set_own(method, value):
    """Your own full name / picture through AccountsService (no password for your own data). True if it worked."""
    try:
        import gi
        gi.require_version("Gio", "2.0")
        from gi.repository import Gio, GLib
        bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
        path = bus.call_sync("org.freedesktop.Accounts", "/org/freedesktop/Accounts", "org.freedesktop.Accounts",
                             "FindUserByName", GLib.Variant("(s)", (os.environ.get("USER") or Path.home().name,)),
                             GLib.VariantType("(o)"), Gio.DBusCallFlags.NONE, 5000, None).unpack()[0]
        bus.call_sync("org.freedesktop.Accounts", path, "org.freedesktop.Accounts.User", method,
                      GLib.Variant("(s)", (value,)), None, Gio.DBusCallFlags.NONE, 30000, None)
        return True
    except Exception:  # noqa: BLE001 – no AccountsService, not allowed … -> the caller uses the root helper
        return False


def square_picture(src, dst, size=256):
    """Any picture -> a centred square PNG (size px) for the login screen. True if it worked."""
    try:
        import gi
        gi.require_version("GdkPixbuf", "2.0")
        from gi.repository import GdkPixbuf
        pb = GdkPixbuf.Pixbuf.new_from_file(src)
        pb = pb.apply_embedded_orientation() or pb
        side = min(pb.get_width(), pb.get_height())
        pb = pb.new_subpixbuf((pb.get_width() - side) // 2, (pb.get_height() - side) // 2, side, side)
        pb = pb.scale_simple(size, size, GdkPixbuf.InterpType.BILINEAR)
        pb.savev(dst, "png", [], [])
        os.chmod(dst, 0o644)
        return True
    except Exception:  # noqa: BLE001
        return False


def load_gtk():
    import gi
    gi.require_version("Gtk", "3.0")
    from gi.repository import GLib, Gtk
    return GLib, Gtk
