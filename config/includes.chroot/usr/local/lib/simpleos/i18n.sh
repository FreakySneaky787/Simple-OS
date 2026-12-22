# Simple OS – translations of the shell tools (#43). Sourced by common.sh and by the tools that do not use it
# (root helpers, screenshot …): ". /usr/local/lib/simpleos/i18n.sh". POSIX sh, safe with "set -u".
# _t "English text" prints the text in the system language (gettext, domain "simpleos",
# /usr/share/locale/<lang>/LC_MESSAGES/simpleos.mo); a text with values goes through printf:
#   printf "$(_t 'Connected to %s')" "$name"
# Always the language of the session (pkexec passes LANG, LANGUAGE and LC_* on to root helpers) or – where there is no
# LANG: a systemd unit, the installer's chroot – of the system (/etc/default/locale): many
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
# No LANG (a root helper in a unit or the installer): our Python filters (progress-filter) get the language as SIMPLEOS_LANG (simpleos/i18n.py
# reads it when the environment names no language). Not LANGUAGE (until 1.2.3): every program reads that one, so
# each call whose output is parsed had to clear it again (#260) – and one that forgot it read German apt lines.
if [ -z "${LANG:-}" ] && [ -z "${SIMPLEOS_LANG:-}" ] && [ -n "$SOS_LANG" ]; then
    SIMPLEOS_LANG=${SOS_LANG%%.*}
    export SIMPLEOS_LANG
fi
# c_run CMD [ARG…]: CMD with English, parseable output – for every program whose output is read (apt, flatpak,
# fwupdmgr, timeshift, nmcli, xrandr, pactl …; #260). UTF-8, so names with umlauts stay intact; without LANGUAGE,
# which a session may set and which wins over LC_ALL in some programs. A subshell: CMD may be a shell function too.
c_run() { (unset LANGUAGE; LC_ALL=C.UTF-8; export LC_ALL; "$@"); }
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
