# Simple OS – when is a screen lock "on its way" or done already? Shared by simpleos-power --lock-now (in the session)
# and the sleep hook /usr/lib/systemd/system-sleep/simpleos-lock (root, empty environment), so both keep the same
# marker and the same grace time (#96, #213). POSIX sh, needs only date, cat, mktemp and mv (sos_wait_front: common.sh too).
# #96: every extra "dm-tool lock" / Session.Lock while LightDM is still switching makes it throw away the login screen
# and start a new one (the pattern that broke unlocking in #88). So a lock leaves the time in the user's runtime dir
# ($XDG_RUNTIME_DIR/simpleos-lock), and for SOS_LOCK_GRACE seconds nobody locks again; and nobody locks a session
# whose VT is not in front any more (the lock screen is).
# Test: SIMPLEOS_TTY_ACTIVE (the file of the active VT instead of /sys/class/tty/tty0/active).
SOS_LOCK_FILE=simpleos-lock     # the marker's name in the runtime dir
SOS_LOCK_GRACE=4                # seconds: LightDM needs about one to switch to the login screen

# The marker lives in a folder that belongs to the user: the sleep hook (root) calls these two only as that user
# (as_owner there, GHSA-579f-4xx5-rmmj). Even so they read only a regular file (a FIFO would block) and write through a
# new file renamed over the old name (a symlink or FIFO there is replaced, never followed).
# A lock was noted in marker $1 in the last SOS_LOCK_GRACE seconds
sos_lock_recent() {
    [ -n "$1" ] && [ -f "$1" ] && [ ! -L "$1" ] && [ -r "$1" ] && read -r _sos_t < "$1" || return 1
    case "$_sos_t" in ''|*[!0-9]*) return 1 ;; esac
    _sos_d=$(($(date +%s) - _sos_t))
    [ "$_sos_d" -ge 0 ] && [ "$_sos_d" -lt "$SOS_LOCK_GRACE" ]
}
# Note a lock in marker $1 now
sos_lock_mark() {
    [ -n "$1" ] || return 1
    _sos_tmp=$(mktemp "$1.XXXXXX" 2>/dev/null) || return 1
    if date +%s > "$_sos_tmp" && mv -f "$_sos_tmp" "$1"; then return 0; fi
    rm -f "$_sos_tmp"; return 1
}
# Is one of the VTs in $1 (" tty7 tty9") in front, i.e. the lock screen not (yet)? Active VT unknown: yes
sos_vt_in_front() {
    _sos_a=$(cat "${SIMPLEOS_TTY_ACTIVE:-/sys/class/tty/tty0/active}" 2>/dev/null)
    [ -n "$_sos_a" ] || return 0
    case " $1 " in *" $_sos_a "*) return 0 ;; esac
    return 1
}
# For the watchers of the session (simpleos-display/simpleos-input --watch): wait until its screen is in front again.
# While the lock screen is, its X server has the screens and input devices: xrandr and xinput from here change nothing,
# and a monitor plugged in or out then left the desktop dark after unlocking. 1 = signed out meanwhile (common.sh)
sos_wait_front() {
    while [ -n "${XDG_VTNR:-}" ] && ! sos_vt_in_front "tty$XDG_VTNR"; do
        sos_session_alive || return 1
        sleep 2
    done
    return 0
}
