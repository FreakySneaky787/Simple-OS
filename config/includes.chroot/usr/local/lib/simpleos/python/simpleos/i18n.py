"""Translations (#43): the system language from /usr/share/locale/<lang>/LC_MESSAGES/simpleos.mo, else English.

_("…") translates now; N_("…") only marks a text for tools/i18n.py that stays English in the code (keys,
comparisons) and is translated where it is shown: _(variable).
"""
import gettext
import os


def _languages():
    """None: gettext's own order (LANGUAGE, LC_ALL, LC_MESSAGES, LANG). When those name no language – a root helper
    in a systemd unit or the installer has none of them – the system language that lib/simpleos/i18n.sh passes as SIMPLEOS_LANG (#260;
    until 1.2.3 it exported LANGUAGE, which apt and every other program read too)."""
    for var in ("LANGUAGE", "LC_ALL", "LC_MESSAGES", "LANG"):
        val = os.environ.get(var)
        if val:
            if val.split(".")[0].split(":")[0] not in ("C", "POSIX"):
                return None
            break
    lang = os.environ.get("SIMPLEOS_LANG")
    return [lang] if lang else None


_ = gettext.translation("simpleos", languages=_languages(), fallback=True).gettext


def N_(text):
    """marks a text for translation (tools/i18n.py) that is translated later, where it is shown"""
    return text


def session_languages():
    """['de_DE', 'de', …] from LANGUAGE/LC_ALL/LC_MESSAGES/LANG – the first one that is set, like gettext"""
    for var in ("LANGUAGE", "LC_ALL", "LC_MESSAGES", "LANG"):
        value = os.environ.get(var, "")
        if value:
            out = []
            for item in value.split(":"):
                code = item.split(".")[0].split("@")[0]
                for c in (code, code.split("_")[0]):
                    if c and c not in out:
                        out.append(c)
            return out
    return []


def localized(path):
    """The translated file next to `path` when the session's language has one (#43): welcome.html ->
    welcome.de.html, whats-new -> whats-new.de; `path` itself in English or without one. The same type back (str or
    Path). One rule for the welcome pages and What's New (#217: two copies)."""
    text = str(path)
    folder, name = os.path.split(text)
    stem, ext = os.path.splitext(name)
    for code in session_languages():
        if code in ("C", "POSIX", "en") or code.startswith("en_"):
            break
        candidate = os.path.join(folder, f"{stem}.{code}{ext}")
        if os.path.isfile(candidate):
            return type(path)(candidate)
    return path
