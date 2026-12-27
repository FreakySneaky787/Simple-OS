# Simple OS – keyboard layouts XKB knows: one check for the tool (simpleos-keyboard-setup) and the root helper
# (simpleos-system-setup --keyboard). POSIX sh, sourced. Test: SIMPLEOS_XKB_LST replaces base.lst.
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
