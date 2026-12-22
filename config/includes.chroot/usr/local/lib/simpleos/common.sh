# Simple OS – shared helpers of the shell tools (flyouts like simpleos-wifi/-volume/-powermenu, simpleos-update,
# -backup, -display … – "grep -l common.sh" lists them; rofi-retry for scripts that cannot include it).
# Include with ". /usr/local/lib/simpleos/common.sh" after SOS_NAME=<tool> (log name, notification sender).
# Pure POSIX sh (dash), no set -e/-u: every caller ends with exit 0 itself and a clear
# notification. Technical details go to ~/.cache/<SOS_NAME>.log.

SOS_NAME=${SOS_NAME:-simpleos}
SOS_TITLE=${SOS_TITLE:-Simple OS}
SOS_ICON=${SOS_ICON:-dialog-information}
SOS_NL='
'

# Translations (#43): _t "English text" in the system language – see i18n.sh
if [ -r "${SIMPLEOS_I18N:-/usr/local/lib/simpleos/i18n.sh}" ]; then
    . "${SIMPLEOS_I18N:-/usr/local/lib/simpleos/i18n.sh}"
else
    _t() { printf '%s' "$1"; }
    sos_esc() { printf '%s' "$1"; }
    c_run() { (unset LANGUAGE; LC_ALL=C.UTF-8; export LC_ALL; "$@"); }
fi
# The tool's name in notifications and window titles (SOS_TITLE=Power …; the texts are in config/i18n/extra.txt)
SOS_TITLE=$(_t "$SOS_TITLE")
[ -n "${SOS_PROMPT:-}" ] && SOS_PROMPT=$(_t "$SOS_PROMPT")

# Error output into the log instead of nowhere (taskbar, Openbox and udiskie discard stderr)
sos_log_init() {
    SOS_LOG_DIR=${XDG_CACHE_HOME:-${HOME:-/tmp}/.cache}
    mkdir -p "$SOS_LOG_DIR" 2>/dev/null || SOS_LOG_DIR=/tmp
    SOS_LOG=$SOS_LOG_DIR/$SOS_NAME.log
    [ -f "$SOS_LOG" ] && [ "$(wc -c < "$SOS_LOG" 2>/dev/null || echo 0)" -gt 100000 ] && rm -f "$SOS_LOG"
    # exec with a failing redirection would end dash -> only redirect if the file is writable
    touch "$SOS_LOG" 2>/dev/null && [ -w "$SOS_LOG" ] && exec 2>>"$SOS_LOG"
    echo "--- $(date '+%F %T' 2>/dev/null) $SOS_NAME $*" >&2
}
sos_log() { echo "$SOS_NAME: $*" >&2; }

# Background loops of the Openbox autostart (night light, dynamic wallpaper, update check, display/input hotplug). Debian keeps a signed-out
# user's processes (logind KillUserProcesses=no), so the loop of the last session can still be alive at the next
# sign-in. sos_single_instance PIDFILE: 0 = go on (this process is now the one), 1 = one of this session runs already.
# A leftover of another session (XDG_SESSION_ID differs) is ended – before, it made the new one quit, and night light,
# wallpaper or update checks did nothing until the next restart.
sos_single_instance() {
    _old= _sess=
    [ -r "$1" ] && read -r _old _sess < "$1" 2>/dev/null
    if [ -n "$_old" ] && [ "$_old" != "$$" ] && kill -0 "$_old" 2>/dev/null; then
        [ "$_sess" = "${XDG_SESSION_ID:-}" ] && return 1
        # its children first (udevadm monitor, the loop's subshell, sleep) – they would stay behind as orphans
        pkill -P "$_old" 2>/dev/null
        kill "$_old" 2>/dev/null
    fi
    echo "$$ ${XDG_SESSION_ID:-}" > "$1" 2>/dev/null
    return 0
}
# 1 when the session's X server is gone (signed out) – the loop should end. Without DISPLAY (tests): always 0.
sos_session_alive() {
    [ -z "${DISPLAY:-}" ] && return 0
    command -v xprop >/dev/null 2>&1 || return 0
    xprop -root -notype _NET_SUPPORTING_WM_CHECK >/dev/null 2>&1
}

# Taskbar indicators (tint2 executors: volume, DND): end with the session (#130). tint2 starts executors as "sh -c …" in
# their own process group and does not end them when the X server goes away (only a reload does); $PPID is that
# "sh -c", which never ends – the helpers stayed after signing out, one more set per sign-in. xprop -spy waits on the
# X connection and ends when it closes: then the whole group (the script, its loop, pactl/sleep) goes.
sos_panel_guard() {
    if [ -n "${DISPLAY:-}" ] && command -v xprop >/dev/null 2>&1; then
        { xprop -root -spy _SIMPLEOS_PANEL >/dev/null 2>&1; kill 0; } &
    fi
}
# Sound (#212: parsed in three tools before): volume of the default output in percent (first channel), its mute
# state, and one step with the one rule – never above 100 % (distorts otherwise), never below 0 %, and "up" keeps a
# value already above 100 % (set in pavucontrol) instead of lowering it. sos_volume_step ±N unmutes, prints the new
# value (the caller needs not ask pactl again) and sets it; exit code that of pactl.
sos_volume() { c_run pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null | sed -n 's/^[^/]*\/ *\([0-9]*\)%.*/\1/p' | head -n 1; }
sos_muted() { c_run pactl get-sink-mute @DEFAULT_SINK@ 2>/dev/null | grep -q yes; }
sos_volume_step() {
    _sos_old=$(sos_volume); sos_is_num "$_sos_old" || _sos_old=0
    _sos_v=$((_sos_old + $1))
    [ "$_sos_v" -gt 100 ] && _sos_v=100
    [ "$_sos_v" -lt 0 ] && _sos_v=0
    [ "$1" -gt 0 ] && [ "$_sos_v" -lt "$_sos_old" ] && _sos_v=$_sos_old
    pactl set-sink-mute @DEFAULT_SINK@ 0 >&2 2>&1
    echo "$_sos_v"
    pactl set-sink-volume @DEFAULT_SINK@ "$_sos_v%" >&2 2>&1
}
# Progress window (#203: started, fed and ended by hand in Backups, Software Store and Software Updates).
# sos_progress_run TITLE DONE HINT CMD [ARG…] runs CMD – a program or a shell function, in this shell – with its
# stdout into simpleos-progress --follow (the window appears with the first line, so after a password dialog) and
# its stderr into the log. Empty TITLE: CMD's STEP lines are the heading; empty HINT: none. The window's app name and
# icon: $SOS_PROGRESS_APP (else $SOS_TITLE), $SOS_ICON. Afterwards: exit code = CMD's, SOS_OUT = its output,
# SOS_SHOWN = 1 if there was a window. "EXIT: rc" ends the window; it waits for it (on success the full bar stands
# briefly, only then the caller's notification). Without the progress tool (sos_progress_ok) or a temp file CMD runs
# without a window – the caller says so itself.
SOS_PROGRESS_BIN=/usr/local/bin/simpleos-progress
sos_progress_ok() { [ -x "$SOS_PROGRESS_BIN" ]; }
sos_progress_run() {
    _sp_title=$1 _sp_done=$2 _sp_hint=$3; shift 3
    SOS_OUT= SOS_SHOWN=0 _sp_pid=
    if ! _sp_feed=$(mktemp 2>/dev/null); then
        SOS_OUT=$("$@" 2>>"${SOS_LOG:-/dev/null}")
        return
    fi
    if sos_progress_ok; then
        "$SOS_PROGRESS_BIN" --follow "$_sp_feed" ${_sp_title:+--title "$_sp_title"} --done "$_sp_done" \
            ${_sp_hint:+--hint "$_sp_hint"} --app "${SOS_PROGRESS_APP:-$SOS_TITLE}" --icon-name "$SOS_ICON" --pid $$ \
            2>>"${SOS_LOG:-/dev/null}" &
        _sp_pid=$! SOS_SHOWN=1
    fi
    "$@" >>"$_sp_feed" 2>>"${SOS_LOG:-/dev/null}"
    _sp_rc=$?
    SOS_OUT=$(cat "$_sp_feed")
    echo "EXIT: $_sp_rc" >> "$_sp_feed"
    [ -n "$_sp_pid" ] && wait "$_sp_pid" 2>/dev/null
    rm -f "$_sp_feed"
    return "$_sp_rc"
}
# sos_notify "text" [low|normal|critical]
# The text is plain text: dunst renders the body as markup (markup = full), so "&", "<", ">" are escaped here – names
# from outside (Wi-Fi, Bluetooth device, USB label, file names) could otherwise break or style the text (#246). The
# summary needs nothing: dunst quotes it itself.
# Category x-simpleos: the dunst battery filter (simpleos-dunst) lets our own notifications like "Power" through
sos_notify() {
    sos_log "notify: $1"
    command -v notify-send >/dev/null && notify-send -u "${2:-normal}" -c x-simpleos -a "$SOS_TITLE" -i "$SOS_ICON" "$SOS_TITLE" "$(sos_esc "$1")" || true
}
# sos_ask "title" "text" "button" -> exit 0 if the button (or the notification itself) was clicked.
# notify-send -A waits for the click; without notify-send or without a click -> 1.
sos_ask() {
    command -v notify-send >/dev/null || return 1
    sos_log "ask: $1 – $2"
    answer=$(notify-send -c x-simpleos -a "$SOS_TITLE" -i "$SOS_ICON" -A "yes=$3" -A "default=$3" "$1" "$(sos_esc "$2")" 2>/dev/null)
    case "$answer" in yes|default) return 0 ;; esac
    return 1
}

# Live session (started from the USB stick or ISO)? The one rule is simpleos-live --check: boot=live or a mounted live
# medium (#214: five tools spelled it themselves). Same package, so no "is it there" test.
sos_is_live() { /usr/local/bin/simpleos-live --check >/dev/null 2>&1; }
sos_is_num() { case "$1" in ''|*[!0-9]*) return 1 ;; esac; return 0; }
# FontAwesome 4 (like the taskbar), $1 = UTF-8 as an octal escape
# (the escape goes into the format itself: no subshell, #216)
sos_fa() { printf "<span font_desc='FontAwesome 11'>$1</span>"; }
# Quiet addition in a menu row ("Connected", "Good" …)
sos_dim() {
    case "$1" in
        *[\&\<\>]*) printf "<span alpha='55%%'>%s</span>" "$(sos_esc "$1")" ;;
        *) printf "<span alpha='55%%'>%s</span>" "$1" ;;
    esac
}

# Rofi does not start at all -> sos_rofi_failed (callers can override the function)
sos_rofi_failed() {
    sos_notify "$(_t 'This window could not open. Please try again.')" critical
    exit 0
}
# Rofi with retries: Esc -> empty output, any other error -> sos_rofi_failed. A new attempt (every 0.05 s, for at most
# about 2 s; until 1.1.1 a fixed 0.3 s – every flyout opened from the start menu waited that long at least once) on
#   - grab errors: right after a taskbar click the mouse click still holds keyboard/mouse
#   - "Rofi already running" (lock file): flyouts started by a click in the start menu (Wi-Fi, Sound, Appearance …)
#     arrive while the start menu Rofi is still closing – Rofi allows only one instance
sos_rofi() {
    command -v rofi >/dev/null || { sos_log "rofi missing"; sos_rofi_failed; }
    rin=$(mktemp) || { sos_log "mktemp failed"; sos_rofi_failed; }
    rerr=$(mktemp) || { rm -f "$rin"; sos_rofi_failed; }
    cat > "$rin"
    rc=1 out= try=0
    while [ "$try" -lt 40 ]; do
        try=$((try + 1))
        # SOS_ROFI_TIMEOUT=SECONDS: a question that answers itself (no answer = Esc, e.g. a display change reverts)
        # shellcheck disable=SC2086
        out=$(${SOS_ROFI_TIMEOUT:+timeout $SOS_ROFI_TIMEOUT} rofi "$@" < "$rin" 2>"$rerr"); rc=$?
        [ "$rc" -eq 0 ] && break
        [ -s "$rerr" ] || break                          # Esc: code 1 without a message
        cat "$rerr" >&2
        grep -qiE 'grab|already running|pidfile' "$rerr" || break   # only these are worth another attempt
        sleep 0.05
    done
    failed=0
    [ "$rc" -ne 0 ] && grep -qiE 'grab|display|fail|error|cannot|unable' "$rerr" && failed=1
    rm -f "$rin" "$rerr"
    [ "$failed" = 1 ] && sos_rofi_failed
    [ "$rc" -eq 0 ] && printf '%s' "$out"
    return 0
}

# Flyout position like Windows 11: SOS_CORNER=1 -> on the right above the taskbar (or below it if the
# bar is at the top via the designer); otherwise centered. 60 px = 40 px bar + 10 px gap + 10 px air; the "Large"
# bar is 8 px higher. The display scale (#41) scales these px with the bar (/usr/local/bin/rofi).
sos_position() {
    [ "${SOS_CORNER:-0}" = 1 ] || { echo "location: center; anchor: center;"; return 0; }
    pos=$(sed -n 's/^position=//p' "${HOME:-/tmp}/.config/simpleos/taskbar" 2>/dev/null)
    off=60
    grep -qx 'size=large' "${HOME:-/tmp}/.config/simpleos/taskbar" 2>/dev/null && off=68
    if [ "$pos" = top ]; then echo "location: north east; anchor: north east; x-offset: -12px; y-offset: ${off}px;"
    else echo "location: south east; anchor: south east; x-offset: -12px; y-offset: -${off}px;"; fi
}

# Menu from rows with a hidden action: sos_add "display (markup)" "action<TAB>data…";
# sos_pick "heading" [width] sets $action/$arg1/$arg2 (empty on Esc)
SOS_ROWS= SOS_ACTS=
sos_add() { SOS_ROWS="$SOS_ROWS$1$SOS_NL"; SOS_ACTS="$SOS_ACTS$2$SOS_NL"; }
sos_pick() {
    lines=$(printf '%s' "$SOS_ROWS" | grep -c . || true)
    # Flyout like Windows 11: a heading instead of a search field (typing still filters), Inter instead of monospace
    idx=$(printf '%s' "$SOS_ROWS" | sos_rofi -dmenu -i -no-custom -format i -markup-rows -p "${SOS_PROMPT:-$SOS_TITLE}" \
        -mesg "$1" -theme-str "window { width: ${2:-440}px; $(sos_position) } mainbox { children: [ message, listview ]; }
                              listview { lines: ${lines:-8}; } element-icon { enabled: false; }
                              textbox { text-color: @fg; }")
    action= arg1= arg2=
    if sos_is_num "$idx"; then
        line=$(printf '%s' "$SOS_ACTS" | sed -n "$((idx + 1))p")
        # fields 1–3 like "cut -f1/-f2/-f3" (a line without a tab: the whole line each time), without 3 processes (#216)
        _t1='	'
        case "$line" in
            *"$_t1"*)
                action=${line%%"$_t1"*} _r=${line#*"$_t1"}
                arg1=${_r%%"$_t1"*}
                case "$_r" in *"$_t1"*) _r=${_r#*"$_t1"}; arg2=${_r%%"$_t1"*} ;; *) arg2= ;; esac ;;
            *) action=$line arg1=$line arg2=$line ;;
        esac
    fi
    SOS_ROWS= SOS_ACTS=
}
