"""Translations (#43): the system language from /usr/share/locale/<lang>/LC_MESSAGES/simpleos.mo, else English.

_("…") translates now; N_("…") only marks a text for tools/i18n.py that stays English in the code (keys,
comparisons) and is translated where it is shown: _(variable).
"""
import gettext
import os


def _languages():
    """None: gettext's own order (LANGUAGE, LC_ALL, LC_MESSAGES, LANG). When those name no language – a root helper
    started by pkexec has none of them – the system language that lib/simpleos/i18n.sh passes as SIMPLEOS_LANG (#260;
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
