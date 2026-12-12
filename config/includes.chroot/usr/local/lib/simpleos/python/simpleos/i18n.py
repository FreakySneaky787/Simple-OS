"""Translations (#43): the system language from /usr/share/locale/<lang>/LC_MESSAGES/simpleos.mo, else English.

_("…") translates now; N_("…") only marks a text for tools/i18n.py that stays English in the code (keys,
comparisons) and is translated where it is shown: _(variable).
"""
import gettext

_ = gettext.translation("simpleos", fallback=True).gettext


def N_(text):
    """marks a text for translation (tools/i18n.py) that is translated later, where it is shown"""
    return text
