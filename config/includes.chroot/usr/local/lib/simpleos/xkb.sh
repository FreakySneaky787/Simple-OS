# Simple OS – keyboard layouts: one place for the tool (simpleos-keyboard-setup), the root helper (simpleos-system-setup
# --keyboard) and the login screen (greeter-screen). POSIX sh, sourced. Test: SIMPLEOS_XKB_LST replaces base.lst.
#
# sos_xkb_known LAYOUT [VARIANT]   0 = known, 1 = not, 2 = the list is missing (nobody can tell)
#   base.lst has the sections "! layout" and "! variant"; a variant's line: "  fr  ch: French (Switzerland)"
sos_xkb_known() {
    _xl=${SIMPLEOS_XKB_LST:-/usr/share/X11/xkb/rules/base.lst}
    [ -r "$_xl" ] || return 2
    awk -v l="$1" -v v="${2:-}" '
        /^! / { sec = $2; next }
        sec == "layout" && $1 == l { okl = 1 }
        sec == "variant" && v != "" && $1 == v && $2 == l ":" { okv = 1 }
        END { exit !(okl && (v == "" || okv)) }' "$_xl"
}

# sos_xkb_latin LAYOUT [VARIANT]   0 = the keys type Latin letters (or nobody can tell), 1 = they do not (Russian, Greek …)
#   XKB itself is asked: a layout like that has 0 or 1 of the letters a–z, every other one at least 18 (591 layouts and
#   variants of Debian 13). Needs no display, takes about 0.03 s.
sos_xkb_latin() {
    _xk=$(printf 'xkb_keymap { xkb_keycodes { include "evdev+aliases(qwerty)" }; xkb_types { include "complete" };
        xkb_compat { include "complete" }; xkb_symbols { include "pc+%s" }; };' "$1${2:+($2)}" | xkbcomp -xkb -w 0 - - 2>/dev/null)
    [ -n "$_xk" ] || return 0
    [ "$(printf '%s\n' "$_xk" | grep -oE '\[ +[a-z],' | sort -u | wc -l)" -ge 10 ]
}
# sos_xkb_pair LAYOUT [VARIANT]    sets _xl and _xv for setxkbmap and /etc/default/keyboard, _xo to the option they need
#   Without Latin letters US English comes first, as the installer does it, and Alt+Shift switches: with Russian alone a
#   password in Latin letters could be typed nowhere – not in the password window, not on the lock screen, not for the
#   encrypted disk.
sos_xkb_pair() {
    _xl=$1 _xv=${2:-} _xo=
    case "$1" in *,*) return 0 ;; esac
    sos_xkb_latin "$1" "${2:-}" || { _xl=us,$1 _xv=,${2:-} _xo=grp:alt_shift_toggle; }
}
