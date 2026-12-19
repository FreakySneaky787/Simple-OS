# Simple OS – translations of the shell tools (#43). Sourced by common.sh and by the tools that do not use it
# (root helpers, screenshot …): ". /usr/local/lib/simpleos/i18n.sh". POSIX sh, safe with "set -u".
# _t "English text" prints the text in the system language (gettext, domain "simpleos",
# /usr/share/locale/<lang>/LC_MESSAGES/simpleos.mo); a text with values goes through printf:
#   printf "$(_t 'Connected to %s')" "$name"
# Always the language of the session or – root via pkexec has no LANG – of the system (/etc/default/locale): many
# tools set LC_ALL=C to read command output, which would otherwise turn every message English. tools/i18n.py finds
# the texts by "_t".
TEXTDOMAIN=simpleos
export TEXTDOMAIN
# sos_locale_var KEY [FILE]: one value of /etc/default/locale (test: SIMPLEOS_LOCALE_FILE) without quotes; the last
# line wins, like pam_env and ". /etc/default/locale" (#206: the one reader for i18n.sh, the root helper and the login
# screen)
# (sed alone: i18n.sh runs at the start of every shell tool, also where PATH has nothing else)
sos_locale_var() {
    sed -n -e "/^$1=/{s/^$1=//;h;}" -e "\${x;s/[\"']//g;p;}" "${2:-${SIMPLEOS_LOCALE_FILE:-/etc/default/locale}}" 2>/dev/null
}
SOS_LANG=${LANG:-}
case "$SOS_LANG" in
    ""|C|C.*|POSIX) SOS_LANG=$(sos_locale_var LANG) || SOS_LANG= ;;   # || : a script with set -e must not end here (#265)
esac
# Root helpers (no LANG): our Python filters (progress-filter) find the language through LANGUAGE; C programs ignore it
# without a LANG, so apt's and dpkg's output – which the helpers read – stays English
if [ -z "${LANG:-}" ] && [ -z "${LANGUAGE:-}" ] && [ -n "$SOS_LANG" ]; then
    LANGUAGE=${SOS_LANG%%.*}
    export LANGUAGE
fi
# gettext only if a catalog exists for one of the languages gettext would look at – LANGUAGE first, then the locale
# (#206): English has none, and one gettext process per text cost 100–300 ms per flyout on old hardware. Without a
# catalog gettext printed the English text anyway, so the output is the same.
_sos_mo=
if command -v gettext >/dev/null 2>&1 && [ -n "$SOS_LANG" ]; then
    _sos_ifs=$IFS; IFS=:
    for _sos_l in ${LANGUAGE:-} $SOS_LANG; do
        _sos_l=${_sos_l%%.*}
        for _sos_c in "$_sos_l" "${_sos_l%%@*}" "${_sos_l%%_*}"; do
            [ -n "$_sos_c" ] && [ -e "/usr/share/locale/$_sos_c/LC_MESSAGES/simpleos.mo" ] && _sos_mo=1
        done
    done
    IFS=$_sos_ifs
fi
if [ -n "$_sos_mo" ]; then
    _t() { LC_ALL=$SOS_LANG gettext -- "$1" 2>/dev/null || printf '%s' "$1"; }
else
    _t() { printf '%s' "$1"; }
fi
unset _sos_mo _sos_ifs _sos_l _sos_c
# sos_esc "text": "&", "<", ">" escaped for Pango markup – Rofi rows and messages, notification bodies (dunst renders
# markup, #246). Here and not in common.sh, so the tools that only source this file have it too. sed only when there
# is something to escape (#216: one sed per row – ~160 processes for a Wi-Fi list of 20 networks).
sos_esc() {
    case "$1" in
        *[\&\<\>]*) printf '%s' "$1" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g' ;;
        *) printf '%s' "$1" ;;
    esac
}
