new_sandbox; helper_mocks   # this part's own $wt and dummies (01-sandbox.sh, #222)
# ---- 4. Backups (simpleos-backup + root helper around timeshift). Test root $bt with a timeshift dummy:
#      list from $bt/ts.list (timeshift format), --create appends a new point, --delete removes it
BH=/usr/local/sbin/simpleos-backup-helper
bt=$(mktemp -d)
mkdir -p "$bt/bin"
cat > "$bt/bin/timeshift" <<'MOCK'
#!/bin/sh
echo "timeshift $*" >> "$BT/ts.log"
[ "${TS_FAIL:-0}" = 1 ] && [ "$1" = --create ] && exit 1
[ "${TS_FAIL:-0}" = 1 ] && [ "$1" = --restore ] && { echo "E: Failed to restore"; exit 1; }
# TS_PROGRESS=1: console progress like timeshift (lines with \r instead of \n)
if [ "${TS_PROGRESS:-0}" = 1 ] && [ "$1" = --create ]; then
    printf 'Estimating system size...\nCreating new snapshot...(RSYNC)\nSynching files with rsync...\n'
    printf '\r 12.50%% complete (14m 2s remaining)\r 12.50%% complete (14m 2s remaining)\r 47.30%% complete (7m 40s remaining)\r100.00%% complete\n'
    printf 'Tagged snapshot: ok\n'
fi
# TS_MODE: real timeshift error texts – timeshift exits with 0 and creates no point
if [ "$1" = --create ] || [ "$1" = --restore ]; then
    case "${TS_MODE:-ok}" in
        livecd)   echo "E: Snapshots cannot be created in Live CD mode"; exit 0 ;;
        nodevice) echo "E: Snapshot device not selected"; exit 0 ;;
        space)    echo "E: Not enough disk space on snapshot device: 2.1 GB free, 9.8 GB required"; exit 0 ;;
        other)    echo "E: rsync returned an error"; exit 0 ;;
    esac
fi
case "$*" in *"--tags O"*) echo "E: Unknown value specified for option --tags (O)."; exit 0 ;; esac
case "$1" in
    --list)
        printf 'Device : /dev/vda1\nMode   : RSYNC\nStatus : OK\n\nNum     Name                 Tags  Description\n'
        printf '%s\n' "------------------------------------------------------------------------------"
        cat "$BT/ts.list" 2>/dev/null ;;
    --create) n=$(($(grep -c . "$BT/ts.list" 2>/dev/null || echo 0) + 1))
              printf '%s    >  2026-10-%02d_09-00-00  O     %s\n' "$n" "$((n + 10))" "$3" >> "$BT/ts.list" ;;
    --delete) grep -v "  $3  " "$BT/ts.list" > "$BT/ts.tmp"; mv "$BT/ts.tmp" "$BT/ts.list" ;;
esac
exit 0
MOCK
# System partition (findmnt -P), devices (blkid -U), LUKS container (lsblk), free space (df)
cat > "$bt/bin/findmnt" <<'MOCK'
#!/bin/sh
case "$*" in
    *" -S UUID="*) echo "${FM_TARGET:-/}" ;;
    *"-o UUID --target /"*) printf 'UUID="%s"\n' "${FM_ROOT_UUID-${FM_UUID-0b1c2d3e-aaaa-bbbb-cccc-1234567890ab}}" ;;
    *) printf 'SOURCE="%s" UUID="%s" FSTYPE="%s"\n' "${FM_SRC:-/dev/vda2}" "${FM_UUID-0b1c2d3e-aaaa-bbbb-cccc-1234567890ab}" "${FM_FS:-ext4}" ;;
esac
MOCK
printf '#!/bin/sh\n[ "$1" = -U ] && [ "$2" = "${BLKID_OK:-0b1c2d3e-aaaa-bbbb-cccc-1234567890ab}" ]\n' > "$bt/bin/blkid"
printf '#!/bin/sh\ncase "$*" in *PKNAME*) echo vda3 ;; *UUID*) echo 99999999-luks-0000-0000-000000000000 ;; esac\n' > "$bt/bin/lsblk"
chmod 0755 "$bt/bin/timeshift" "$bt/bin/findmnt" "$bt/bin/blkid" "$bt/bin/lsblk"
printf '0    >  2026-09-01_10-00-00  O     Before system update\n1    >  2026-09-02_11-30-00  O\n2    >  2026-09-03_12-45-00  O     Before installing drivers\n' > "$bt/ts.list"
BHX="env SIMPLEOS_BACKUP_ROOT=$bt BT=$bt SIMPLEOS_LIVE=0 $BH"
check "Backup: list read wrong (newest first, empty description)" \
      "[ \"\$($BHX --list)\" = \"\$(printf '2026-09-03_12-45-00\tO\tBefore installing drivers\n2026-09-02_11-30-00\tO\t\n2026-09-01_10-00-00\tO\tBefore system update')\" ]"
check "Backup: create a point (without --tags: timeshift 22.11 rejects '--tags O')" \
      "$BHX --create 'Before drivers (v2)' >/dev/null && grep -qx 'timeshift --create --comments Before drivers (v2) --scripted' $bt/ts.log"
check "Backup: dangerous description accepted" "! $BHX --create 'x; rm -rf /' >/dev/null 2>&1 && ! grep -q 'rm -rf' $bt/ts.log"
check "Backup: live session not rejected (exit 4)" "env SIMPLEOS_BACKUP_ROOT=$bt BT=$bt SIMPLEOS_LIVE=1 $BH --create x >/dev/null 2>&1; [ \$? -eq 4 ]"
check "Backup: invalid name accepted" "! $BHX --restore '../../etc' >/dev/null 2>&1 && ! grep -q -- '--restore' $bt/ts.log"
check "Backup: unknown point accepted" "! $BHX --restore 2020-01-01_00-00-00 >/dev/null 2>&1 && ! grep -q -- '--restore' $bt/ts.log"
check "Backup: restore without --scripted --yes --skip-grub" \
      "$BHX --restore 2026-09-03_12-45-00 >/dev/null && grep -qx 'timeshift --restore --snapshot 2026-09-03_12-45-00 --scripted --yes --skip-grub' $bt/ts.log"
# #233: "$TSOUT.rc" next to the mktemp file was a name another account could take first – the restore then counted as
# failed. A mktemp that always answers the same file, with "<file>.rc" already taken (a directory):
# (the test root's bin/ comes first in the helper's PATH – there for this one check)
mkdir -p "$bt/taken.rc"; : > "$bt/ts.log"
printf '#!/bin/sh\nif [ "$1" = -d ]; then exec %s -d; fi\n: > "%s/taken"; echo "%s/taken"\n' "$MKTEMP_BIN" "$bt" "$bt" > "$bt/bin/mktemp"; chmod 0755 "$bt/bin/mktemp"
check "Backup: a taken temp name next to the output makes a restore 'fail' (#233)" \
      "$BHX --restore 2026-09-03_12-45-00 >/dev/null 2>&1 && grep -q -- '--restore --snapshot 2026-09-03_12-45-00' $bt/ts.log"
rm -rf "$bt/bin/mktemp" "$bt/taken" "$bt/taken.rc"
# Integrity: complete point, damaged info.json, missing system files, point on another device
mkdir -p "$bt/timeshift/snapshots/2026-09-03_12-45-00/localhost/etc" "$bt/timeshift/snapshots/2026-09-03_12-45-00/localhost/usr/bin" \
         "$bt/timeshift/snapshots/2026-09-01_10-00-00/localhost"
echo '{"name": "2026-09-03_12-45-00", "comments": "Before installing drivers"}' > "$bt/timeshift/snapshots/2026-09-03_12-45-00/info.json"
echo 'PRETTY_NAME="Simple OS"' > "$bt/timeshift/snapshots/2026-09-03_12-45-00/localhost/etc/os-release"
echo '{broken' > "$bt/timeshift/snapshots/2026-09-01_10-00-00/info.json"
check "Backup integrity: complete point not 'ok'" "[ \"\$($BHX --check 2026-09-03_12-45-00)\" = ok ]"
check "Backup integrity: damaged info.json not detected" "! $BHX --check 2026-09-01_10-00-00 >/dev/null 2>&1"
rm -rf "$bt/timeshift/snapshots/2026-09-03_12-45-00/localhost/usr"
check "Backup integrity: missing system files not detected" "! $BHX --check 2026-09-03_12-45-00 >/dev/null 2>&1"
check "Backup integrity: point on another device not 'listed'" "[ \"\$($BHX --check 2026-09-02_11-30-00)\" = listed ]"
check "Backup: automatic switch" "$BHX --auto on && [ \"\$($BHX --auto status)\" = on ] && $BHX --auto off && [ \"\$($BHX --auto status)\" = off ]"
: > "$bt/ts.log"
check "Backup before update despite 'off'" "$BHX --before-update && [ ! -s $bt/ts.log ]"
printf '0    >  2026-08-01_10-00-00  O     Before system update\n1    >  2026-08-02_10-00-00  O     Before system update\n2    >  2026-08-03_10-00-00  O     Before system update\n3    >  2026-08-04_10-00-00  O     My own point\n' > "$bt/ts.list"
$BHX --auto on
check "Backup before update: point missing or old ones not cleaned up (keep 3, own ones stay)" \
      "$BHX --before-update >/dev/null && grep -q 'timeshift --create --comments Before system update' $bt/ts.log &&
       grep -qx 'timeshift --delete --snapshot 2026-08-01_10-00-00 --scripted --yes' $bt/ts.log &&
       ! grep -q 'delete --snapshot 2026-08-02' $bt/ts.log && grep -q 'My own point' $bt/ts.list && [ \$(grep -c 'Before system update' $bt/ts.list) -eq 3 ]"
check "Update creates no restore point" "grep -q 'simpleos-backup-helper --before-update' /usr/local/sbin/simpleos-system-setup"
# User interface (Rofi) with a pkexec dummy that really runs the helper
# Live progress: timeshift output (\r lines) -> STAGE/PROGRESS, timeshift's exit code kept despite the pipe
# (fresh list: the dummy numbers new points by line count, otherwise the name collides with an old one)
printf '0    >  2026-09-01_10-00-00  O     Before system update\n' > "$bt/ts.list"
: > "$bt/ts.log"
check "Backup: timeshift progress not passed on live (STAGE/PROGRESS)" \
      "out=\$(env TS_PROGRESS=1 $BHX --create Progress 2>/dev/null) &&
       printf '%s\n' \"\$out\" | grep -qx 'STAGE: Measuring the system' && printf '%s\n' \"\$out\" | grep -qx 'STAGE: Copying system files' &&
       printf '%s\n' \"\$out\" | grep -qx 'PROGRESS: 47.30 7m 40s' && printf '%s\n' \"\$out\" | grep -qx 'PROGRESS: 100.00' &&
       [ \$(printf '%s\n' \"\$out\" | grep -c '^PROGRESS: 12.50') -eq 1 ] && printf '%s\n' \"\$out\" | grep -qx 'STAGE: Finishing up'"
check "Backup: timeshift's exit code gets lost in the progress pipe" \
      "! env TS_FAIL=1 $BHX --restore 2026-09-03_12-45-00 >/dev/null 2>&1"
check "Backup: progress does not end up in the log (stderr)" \
      "env TS_PROGRESS=1 $BHX --create Progress2 2>&1 >/dev/null | grep -q '47.30% complete'"
# simpleos-progress without a display: dunst bar (int:value, stack tag), ends at EXIT, never its own error message
PG=/usr/local/bin/simpleos-progress
check "simpleos-progress: Python syntax error" "$PYSYNTAX $PG"
pf=$(mktemp)
printf 'STEP: Creating 2026-10-01_14-30-00\nSTAGE: Copying system files\nPROGRESS: 47.3 7m 40s\nEXIT: 1\n' > "$pf"
rm -rf "${S:?}"; mkdir -p "$S"
check "simpleos-progress: does not end at EXIT without a display" \
      "$ENV -i HOME=$wt/home WT=$S PATH=$wt/mock:$wt/sys timeout 10 $PG --follow $pf --title 'Creating a restore point' >/dev/null 2>&1"
check "simpleos-progress: dunst bar missing (stack tag, int:value 47, stage, title instead of raw name)" \
      "grep -q 'string:x-dunst-stack-tag:simpleos-progress' $S/notify && grep -q 'int:value:47 ' $S/notify &&
       grep -q 'Copying system files' $S/notify && grep -q 'Creating a restore point' $S/notify && ! grep -q '2026-10-01_14-30-00' $S/notify"
check "simpleos-progress: failure creates its own/critical message or gets stuck" \
      "! grep -q -- '-u critical' $S/notify && grep 'stack-tag:simpleos-progress' $S/notify | tail -n 1 | grep -q -- '-t 1 '"
rm -rf "${S:?}"; mkdir -p "$S"
printf 'STEP: Installing R&D <tools>\nSTAGE: a < b\nPROGRESS: 47.3\nEXIT: 0\n' > "$pf"
check "simpleos-progress: '&' and '<' in the notification not escaped (dunst reads markup, #269)" \
      "$ENV -i HOME=$wt/home WT=$S PATH=$wt/mock:$wt/sys timeout 10 $PG --follow $pf >/dev/null 2>&1 &&
       grep -q 'Installing R&amp;D &lt;tools&gt;' $S/notify && ! grep -q 'R&D' $S/notify"
rm -rf "${S:?}"; mkdir -p "$S"
printf 'FREE: 1\nEXIT: 6\n' > "$pf"
check "simpleos-progress: message although the operation never started (e.g. password cancelled)" \
      "$ENV -i HOME=$wt/home WT=$S PATH=$wt/mock:$wt/sys timeout 10 $PG --follow $pf >/dev/null 2>&1 && [ ! -s $S/notify ]"
printf 'STEP: x\n' > "$pf"
check "simpleos-progress: waits forever although the caller is gone (--pid)" \
      "$ENV -i HOME=$wt/home WT=$S PATH=$wt/mock:$wt/sys timeout 10 $PG --follow $pf --pid 999999 >/dev/null 2>&1"
rm -f "$pf"
# (window timing: its own timer, not the frame clock – a Broadway check in part 45)
# Plain rendering: paint() without a window into an image – 3 px arc on a ring, pill solid in the accent color,
# swinging block, colors exactly from simpleos-theme (Mocha/Latte); no gradients/particles/shine
check "simpleos-progress: effects (gradients, particles, shine, pulse) not removed" \
      "! grep -qE 'Gradient|particle|random|shimmer|paint_with_alpha|pulse' $PG && grep -q '^STROKE = 3 ' $PG"
cat > "$wt/pgtest.py" <<'PGTEST'
import importlib.machinery, importlib.util, math, sys, tempfile
import cairo
ld = importlib.machinery.SourceFileLoader("sp", sys.argv[1])
sp = importlib.util.module_from_spec(importlib.util.spec_from_loader("sp", ld)); ld.exec_module(sp)
def render(view, pal, t):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, sp.W, sp.height(view))
    sp.paint(cairo.Context(s), view, pal, t); s.flush()
    data, stride = s.get_data(), s.get_stride()
    def px(x, y):
        o = int(y) * stride + int(x) * 4
        b, g, r, a = data[o:o + 4]
        return "#%02x%02x%02x" % (r, g, b)
    return px
def theme(text):
    with tempfile.NamedTemporaryFile("w", delete=False) as f:
        f.write(text)
    return sp.theme(f.name)
for th, want in (("mode=dark\naccent=blue\n", ("#1e1e2e", "#313244", "#89b4fa")),
                 ("mode=light\naccent=mauve\n", ("#eff1f5", "#ccd0da", "#8839ef"))):
    pal = theme(th)
    assert (pal["bg"], pal["track"], pal["accent"]) == want, (th, pal)
    bg, track, accent = want
    cx, cy, r = sp.layout_geometry({})["spin"]
    bx, by, bw, bh = sp.layout_geometry({})["bar"]
    px = render({"title": "T", "message": "M", "pct": 50.0, "elapsed": "0:01"}, pal, 0.0)
    pol = lambda rad, ang: px(cx + rad * math.cos(ang) + 0.5, cy + rad * math.sin(ang) + 0.5)
    assert px(sp.W - 8, sp.height({}) - 8) == bg, "background not from the theme"
    assert pol(r, math.pi / 4) == accent, "arc missing/wrong color"
    assert pol(r, math.pi + 0.6) == track, "ring missing/wrong color"
    for rad in (r - 3.2, r + 3.2):  # slim: 3 px stroke
        assert pol(rad, math.pi / 4) == bg and pol(rad, math.pi + 0.6) == bg, ("stroke not slim", rad)
    mid = by + bh / 2
    assert px(bx + bw * 0.25, mid) == accent and px(bx + bw * 0.49, mid) == accent, "pill not filled solid"
    assert px(bx + bw * 0.75, mid) == track, "track behind the fill missing"
    assert px(bx + bw * 0.25, by - 2) == bg and px(bx + bw * 0.25, by + bh + 1) == bg, "bar not slim"
    px = render({"title": "T", "pct": None}, pal, 0.0)
    assert px(bx + bw * 0.12, mid) == accent and px(bx + bw * 0.6, mid) == track, "block not at the start"
    px = render({"title": "T", "pct": None}, pal, 1.5)
    assert px(bx + bw * 0.88, mid) == accent and px(bx + bw * 0.4, mid) == track, "block does not swing"
    px = render({"title": "T", "pct": 30, "done": True}, pal, 0.0)
    assert px(bx + bw * 0.95, mid) == accent and pol(r, math.pi + 0.6) == accent, "done: bar/ring not full"
# #217: a redraw of the turning arc alone lays out no text; a text is laid out once, not in every frame; "left" is
# translated (it was English in German windows)
sp._LAYOUTS.clear()
surf = cairo.ImageSurface(cairo.FORMAT_ARGB32, sp.W, sp.height({}))
cr = cairo.Context(surf); cx, cy, r = sp.layout_geometry({})["spin"]; cr.rectangle(cx - 13, cy - 13, 26, 26); cr.clip()
v = {"title": "Installing", "message": "M", "pct": 50.0, "elapsed": "0:01", "remaining": "2 min"}
sp.paint(cr, v, pal, 0.0); assert not sp._LAYOUTS, list(sp._LAYOUTS)
sp.paint(cairo.Context(surf), v, pal, 0.0); n = len(sp._LAYOUTS); assert n == 4, list(sp._LAYOUTS)
sp.paint(cairo.Context(surf), v, pal, 0.5); assert len(sp._LAYOUTS) == n, list(sp._LAYOUTS)
assert ("2 min left · 0:01", 9, False, None) in sp._LAYOUTS, list(sp._LAYOUTS)
sp._ = lambda t: "noch {remaining}" if t == "{remaining} left" else t
sp.paint(cairo.Context(surf), v, pal, 0.0); assert ("noch 2 min · 0:01", 9, False, None) in sp._LAYOUTS, list(sp._LAYOUTS)
# Input: apt, pacman, timeshift, zenity, key lines; machine lines (FREE:) ignored
cases = {"Progress: [ 45%]": (45, ""), "(2/5) installing vim  [######-----]  40%": (40, "(2/5) installing vim"),
         " 47.30% complete (7m 40s remaining)": (47.3, ""), "70": (70, ""), "# Copying files": (None, "Copying files"),
         "STAGE: Copying": (None, "Copying"), "PERCENT: 12": (12, ""), "FREE: 5000": (None, ""),
         # #120: apt/dpkg's own lines are neither the description nor a percentage
         "Unpacking apt (2.6.2) over (2.6.1) ...": (None, ""), "(Reading database ... 45%(Reading database ... 100%": (None, ""),
         "Setting up apt (2.6.2) ...": (None, ""), "Processing triggers for man-db (2.11.2-2) ...": (None, ""),
         "Preparing to unpack .../apt_2.6.2_amd64.deb ...": (None, ""), "E: Sub-process failed": (None, "E: Sub-process failed")}
for line, (pct, msg) in cases.items():
    st = sp.State("T"); st.feed(line)
    assert st.pct == pct and st.message == msg, (line, st.pct, st.message)
st = sp.State("T"); st.feed(" 47.30% complete (7m 40s remaining)"); assert st.remaining == "7m 40s", st.remaining
st = sp.State("T"); st.feed("FREE: 5000"); assert not st.started
# #119: 0 % = nothing measurable yet -> gliding block (pct None), never "???" or a time at 0 %; HINT replaces --hint
for l in (" 0.00% complete (??? remaining)", "PROGRESS: 0.00 ???", "PROGRESS: 0", "0"):
    st = sp.State("T"); st.feed(l)
    assert st.pct is None and st.remaining == "" and st.started, (l, st.pct, st.remaining)
st = sp.State("T"); st.feed("PROGRESS: 12 ???"); assert st.pct == 12 and st.remaining == "", st.remaining
st = sp.State("T"); st.feed("HINT: Takes a while"); assert st.hint == "Takes a while" and st.message == ""
st.feed("HINT:"); assert st.hint is None
st.feed("HINT: x"); st.feed("STEP: Installing updates"); assert st.hint is None
# new step -> its own progress (the bar does not jump back from 100), title stays, no raw name
st = sp.State("Installing updates", fixed_title=True)
for l in ("STEP: Checking", "PROGRESS: 100", "STEP: Restoring 2026-10-01_14-30-00"):
    st.feed(l)
assert st.pct is None and st.title == "Installing updates" and "2026" not in st.message, (st.pct, st.title, st.message)
a = sp.parse(["--title", "X", "--message", "Y", "--percent", "150"]); assert (a.title, a.message, a.percent) == ("X", "Y", 100.0)
a = sp.parse(["--title", "X", "--indeterminate"]); assert a.indeterminate and a.percent is None
PGTEST
check "simpleos-progress: rendering/theme/input parser (paint, State, parse)" "python3 $wt/pgtest.py $PG"
check "simpleos-progress: --percent and --indeterminate accepted together" \
      "$PG --title T --percent 5 --indeterminate >/dev/null 2>&1; [ \$? -eq 2 ]"
check "simpleos-progress: invalid percentage accepted" "$PG --title T --percent abc >/dev/null 2>&1; [ \$? -eq 2 ]"
check "simpleos-progress: CLI parameters missing in --help" \
      "h=\$($PG --help) && ok=1 && for o in --title --message --percent --indeterminate; do printf '%s' \"\$h\" | grep -q -- \"\$o\" || ok=0; done; [ \$ok = 1 ]"
rm -rf "${S:?}"; mkdir -p "$S"
printf '10\n# Downloading\nProgress: [ 60%%]\n' > "$wt/pgin"
check "simpleos-progress: STDIN pipe (zenity/apt) not read or does not end with the end of the pipe" \
      "cat $wt/pgin | $ENV -i HOME=$wt/home WT=$S PATH=$wt/mock:$wt/sys timeout 10 $PG --title Installing --app Updates >/dev/null 2>&1 &&
       grep -q 'Downloading' $S/notify && grep 'stack-tag:simpleos-progress' $S/notify | tail -n 1 | grep -q -- '-t 1 .*int:value:100 Updates Installing'"
rm -rf "${S:?}"; mkdir -p "$S"
check "simpleos-progress: static call (--message, --percent, without input) wrong or does not end (--timeout)" \
      "$ENV -i HOME=$wt/home WT=$S PATH=$wt/mock:$wt/sys timeout 10 $PG --title Working --message 'Please wait' --percent 30 --timeout 0.5 </dev/null >/dev/null 2>&1 &&
       grep -q 'int:value:30 ' $S/notify && grep -q 'Please wait' $S/notify"
rm -f "$wt/pgtest.py" "$wt/pgin"
cp "$wt/mock/pkexec" "$wt/pkexec-log"
# pkexec runner: really runs the helper; LIST_FAIL_FROM=n makes the n-th call of --list fail
cat > "$wt/mock/pkexec" <<'MOCK'
#!/bin/sh
echo "$*" >> "$WT/pkexec"
[ -n "$PKEXEC_RC" ] && exit "$PKEXEC_RC"
if [ -n "$LIST_FAIL_FROM" ] && [ "$2" = --list ]; then
    n=$(( $(cat "$WT/listcalls" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$WT/listcalls"
    [ "$n" -ge "$LIST_FAIL_FROM" ] && exit 1
fi
exec "$@"
MOCK
chmod 0755 "$wt/mock/pkexec"
printf '0    >  2026-09-01_10-00-00  O     Before system update\n1    >  2026-09-03_12-45-00  O     Before installing drivers\n' > "$bt/ts.list"
$BHX --auto off
BU=/usr/local/bin/simpleos-backup
BV="SIMPLEOS_BACKUP_ROOT=$bt BT=$bt SIMPLEOS_LIVE=0"
hcase "$BU" "overview" "" "$BV" "-" \
    '[ "$(row 0 1)" = "Create restore point now" ] && [ "$(row 0 2)" = "Restore point before updates  Off" ] &&
     [ "$(row 0 3)" = "3 Sep 2026, 12:45  Before installing drivers" ] && [ "$(row 0 4)" = "1 Sep 2026, 10:00  Before system update" ] &&
     grep -q "2 restore points" $S/rofi.args'
: > "$bt/ts.log"
hcase "$BU" "restore a point (with a question)" "" "$BV" "2 0 0 -" \
    '[ "$(row 1 1)" = "Restore this point…" ] && [ "$(row 2 1)" = "Yes, restore and restart" ] &&
     grep -qx "timeshift --restore --snapshot 2026-09-03_12-45-00 --scripted --yes --skip-grub" '"$bt"'/ts.log'
: > "$bt/ts.log"
hcase "$BU" "restore cancelled" "" "$BV" "2 0 1 -" '! grep -q -- "--restore" '"$bt"'/ts.log'
hcase "$BU" "new point with a name" "" "$BV" "0 Pre-drivers -" \
    'grep -q "timeshift --create --comments Pre-drivers --scripted" '"$bt"'/ts.log && grep -q "Restore point created" $S/notify'
cp "$bt/ts.list" "$bt/ts.keep"
hcase "$BU" "new point: umlauts stay in the name (#274)" "" "$BV" "0 Treiber-Änderung;(Größe) -" \
    'grep -q "timeshift --create --comments Treiber-Änderung(Größe) --scripted" '"$bt"'/ts.log'
de_mock
hcase "$BU --create" "new point without a name: named in the system language (#274)" "" "$BV $DE" "" \
    'grep -q "timeshift --create --comments de:Restore point --scripted" '"$bt"'/ts.log'
rm -f "$wt/mock/gettext"
check "Backup: a description with a line break accepted" "! $BHX --create \"\$(printf 'good\nx; rm')\" >/dev/null 2>&1"
mv "$bt/ts.keep" "$bt/ts.list"   # the cases below count the rows
hcase "$BU" "turn on automatic" "" "$BV" "1 -" '[ -f '"$bt"'/etc/simpleos/backup-before-updates ] && [ "$(row 1 2)" = "Restore point before updates  On" ]'
hcase "$BU" "check a point: damage detected" "" "$BV" "3 1 -" 'grep -q "damaged or incomplete" $S/notify'
hcase "$BU" "password cancelled" "" "$BV PKEXEC_RC=126" "" 'grep -q "No password entered" $S/notify && [ ! -e $S/rofi.0 ]'
hcase "$BU" "live session -> hint" "" "SIMPLEOS_LIVE=1" "" 'grep -q "Backups can only be created on an installed system." $S/notify && [ ! -e $S/pkexec ]'
hcase "$BU" "timeshift fails -> message without guessing about disk space" "" "$BV TS_FAIL=1" "0 x -" \
    'grep -q "could not be created. Details" $S/notify && ! grep -qi "space" $S/notify'
# Progress: without a display as a dunst bar; exactly ONE result notification afterwards, no extra "Creating…" notification
hcase "$BU" "progress while creating" "" "$BV TS_PROGRESS=1" "0 With-bar -" \
    'grep -q "string:x-dunst-stack-tag:simpleos-progress" $S/notify && grep -q "int:value:" $S/notify &&
     [ "$(grep -c "Restore point created." $S/notify)" -eq 1 ] && ! grep -qs "The first one copies" $S/notify &&
     [ "$(tail -n 1 $S/notify | grep -c "Restore point created.")" -eq 1 ] && ! grep -q "^EXIT\|PROGRESS:" $S/out'
hcase "$BU" "progress: error -> bar gone, only the log hint" "" "$BV TS_MODE=other" "0 x -" \
    '[ "$(grep -c -- "-u critical" $S/notify)" -eq 1 ] && grep -q "Details: ~/.cache/simpleos-backup.log" $S/notify &&
     ! grep -qs "Restore point created" $S/notify'
# ---- Backup: first setup (timeshift.json) and clean error classes
TJ=$bt/etc/timeshift/timeshift.json
rm -f "$TJ"
check "Backup first setup: timeshift.json not created (partition of /, RSYNC, home excluded)" \
      "$BHX --setup 2>/dev/null && python3 -c 'import json, sys
c = json.load(open(sys.argv[1]))
assert c[\"backup_device_uuid\"] == \"0b1c2d3e-aaaa-bbbb-cccc-1234567890ab\" and c[\"btrfs_mode\"] == \"false\" and c[\"do_first_run\"] == \"false\", c
assert c[\"exclude\"] == [\"/root/**\", \"/home/*/**\"] and all(c[\"schedule_\" + k] == \"false\" for k in (\"monthly\", \"weekly\", \"daily\", \"hourly\", \"boot\")), c' $TJ"
echo '{"backup_device_uuid": "", "exclude": ["/srv/**"], "count_daily": "9"}' > "$TJ"
check "Backup first setup: existing settings overwritten" \
      "$BHX --setup 2>/dev/null && python3 -c 'import json, sys
c = json.load(open(sys.argv[1])); assert c[\"exclude\"] == [\"/srv/**\"] and c[\"count_daily\"] == \"9\" and c[\"backup_device_uuid\"], c' $TJ"
echo '{"backup_device_uuid": "0b1c2d3e-aaaa-bbbb-cccc-1234567890ab", "btrfs_mode": "true"}' > "$TJ"
check "Backup first setup: valid target device touched" "$BHX --setup 2>/dev/null && grep -q '\"btrfs_mode\": \"true\"' $TJ"
rm -f "$TJ"
check "Backup first setup: LUKS container not entered" \
      "env FM_SRC=/dev/mapper/luks-root $BHX --setup 2>/dev/null && grep -q '\"parent_device_uuid\": \"99999999-luks-0000-0000-000000000000\"' $TJ"
rm -f "$TJ"; : > "$bt/ts.log"
check "Backup: overlay/live root not detected as 'no target device' (exit 5)" \
      "env FM_FS=overlay FM_UUID= $BHX --create Test >/dev/null 2>&1; [ \$? -eq 5 ] && [ ! -e $TJ ] && ! grep -q -- '--create' $bt/ts.log"
check "Backup: partition without a UUID not exit 5" "env FM_UUID= $BHX --create Test >/dev/null 2>&1; [ \$? -eq 5 ]"
check "Backup: not enough space not detected beforehand (exit 6, FREE/NEED, no timeshift call)" \
      "out=\$(env SIMPLEOS_FAKE_DISK='/=600000000000:500000000' $BHX --create Test 2>/dev/null); rc=\$?; [ \$rc -eq 6 ] &&
       [ \"\$out\" = 'FREE: 500000000
NEED: 1000000000
PATH: /' ] && ! grep -q -- '--create' $bt/ts.log"
check "Backup helper: space still measured with df" "! grep -qE '(^|[^a-z_])df( |\$)' $BH && grep -q 'shutil.disk_usage' $BH"
# Space measurement: shutil.disk_usage on timeshift's target, fallbacks on error/0 bytes, threshold 5 GB before the first point
SPACE="$BHX --space"
check "Space: real shutil.disk_usage('/') not used" \
      "out=\$($SPACE 2>/dev/null); free=\$(printf '%s\n' \"\$out\" | sed -n 's/^FREE: //p');
       py=\$(python3 -c 'import shutil; print(shutil.disk_usage(\"/\").free)');
       [ -n \"\$free\" ] && [ \$(( free > py ? free - py : py - free )) -lt 200000000 ] && printf '%s\n' \"\$out\" | grep -qx 'PATH: /'"
check "Space: target device reports total size 0 -> no fallback to '/'" \
      "out=\$(env FM_TARGET=/mnt/backup SIMPLEOS_FAKE_DISK='/mnt/backup=0:0;/=600000000000:50000000000' $SPACE 2>/dev/null) &&
       printf '%s\n' \"\$out\" | grep -qx 'FREE: 50000000000' && printf '%s\n' \"\$out\" | grep -qx 'PATH: /'"
check "Space: query error on the target device -> no fallback" \
      "out=\$(env FM_TARGET=/mnt/gone SIMPLEOS_FAKE_DISK='/=600000000000:40000000000' $SPACE 2>/dev/null) && printf '%s\n' \"\$out\" | grep -qx 'FREE: 40000000000'"
check "Space: other target device – '/' wrongly measured as well" \
      "out=\$(env FM_TARGET=/mnt/usb FM_ROOT_UUID=ffffffff-root SIMPLEOS_FAKE_DISK='/mnt/usb=64000000000:200000000;/=600000000000:400000000000' $SPACE 2>/dev/null);
       [ \$? -eq 6 ] && printf '%s\n' \"\$out\" | grep -qx 'FREE: 200000000' && printf '%s\n' \"\$out\" | grep -qx 'PATH: /mnt/usb'"
check "Space: not measurable -> space warning anyway" \
      "out=\$(env FM_TARGET=/mnt/gone FM_ROOT_UUID=ffffffff-root SIMPLEOS_FAKE_DISK='/nowhere=1:1' $SPACE 2>/dev/null) && printf '%s\n' \"\$out\" | grep -qx 'FREE: '"
check "Space: really full not detected" "out=\$(env SIMPLEOS_FAKE_DISK='/=600000000000:0' $SPACE 2>/dev/null); [ \$? -eq 6 ] && printf '%s\n' \"\$out\" | grep -qx 'FREE: 0'"
cp "$bt/ts.list" "$bt/ts.list.keep"; : > "$bt/ts.list"
check "Space: the first point does not need 5 GB" \
      "out=\$(env SIMPLEOS_FAKE_DISK='/=600000000000:3000000000' $SPACE 2>/dev/null); [ \$? -eq 6 ] && printf '%s\n' \"\$out\" | grep -qx 'NEED: 5000000000'"
check "Space: 6 GB not enough for the first point" "env SIMPLEOS_FAKE_DISK='/=600000000000:6000000000' $SPACE >/dev/null 2>&1"
# #147: the first point needs what the system really uses (+10 %), at least 1 GB; 5 GB only when not measurable
check "Space: first point not sized from the system (8 GB used -> 8.8 GB)" \
      "out=\$(env SIMPLEOS_FAKE_USED=8000000000 SIMPLEOS_FAKE_DISK='/=600000000000:6000000000' $SPACE 2>/dev/null); [ \$? -eq 6 ] && printf '%s\n' \"\$out\" | grep -qx 'NEED: 8800000000'"
check "Space: a small system's first point needs less than 1 GB" \
      "out=\$(env SIMPLEOS_FAKE_USED=300000000 SIMPLEOS_FAKE_DISK='/=600000000000:3000000000' $SPACE 2>/dev/null) && printf '%s\n' \"\$out\" | grep -qx 'NEED: 1000000000'"
check "Space: unmeasurable system size -> not 5 GB" \
      "out=\$(env SIMPLEOS_FAKE_USED=x SIMPLEOS_FAKE_DISK='/=600000000000:3000000000' $SPACE 2>/dev/null); [ \$? -eq 6 ] && printf '%s\n' \"\$out\" | grep -qx 'NEED: 5000000000'"
# Flatpak keeps every file twice as a hard link (repo and deploy); timeshift's copy has both in full – 3 GB of apps became
# 6.6 GB and filled the disk although the check had said "enough"
btf=$bt/var/lib/flatpak; mkdir -p "$btf/repo" "$btf/app"; head -c 1048576 /dev/zero > "$btf/repo/a"; ln "$btf/repo/a" "$btf/app/a"
check "Space: Flatpak's hard-linked files, copied twice, are not counted" \
      "n=\$(env SIMPLEOS_FAKE_USED=8000000000 SIMPLEOS_FAKE_DISK='/=600000000000:90000000000' $SPACE 2>/dev/null | sed -n 's/^NEED: //p'); [ \"\$n\" -gt 8801000000 ] && [ \"\$n\" -lt 8802000000 ]"
rm -rf "$btf"
mv "$bt/ts.list.keep" "$bt/ts.list"
check "Space: live session not rejected" "env SIMPLEOS_BACKUP_ROOT=$bt BT=$bt SIMPLEOS_LIVE=1 $BH --space >/dev/null 2>&1; [ \$? -eq 4 ]"
for c in 'livecd|4' 'nodevice|5' 'space|6' 'other|1'; do
    check "Backup: timeshift message '${c%%|*}' (exit 0 from timeshift) not classified as exit ${c#*|}" \
          "env TS_MODE=${c%%|*} $BHX --create Test >/dev/null 2>&1; [ \$? -eq ${c#*|} ]"
done
check "Backup: 'Live CD mode' reported as a disk space problem" "! env TS_MODE=livecd $BHX --create Test 2>/dev/null | grep -q '^FREE:'"
check "Backup: restore despite 'Live CD mode' as success" "env TS_MODE=livecd $BHX --restore 2026-09-03_12-45-00 >/dev/null 2>&1; [ \$? -eq 4 ]"
rm -f "$TJ"
hcase "$BU" "window: no target device" "" "$BV FM_FS=overlay FM_UUID=" "0 x -" \
    'grep -q "No backup location is set up" $S/notify && ! grep -qi "free space" $S/notify'
# Exactly ONE notification: not enough space -> only the space warning (checked before "Creating…", no log hint)
: > "$bt/ts.log"
hcase "$BU" "window: not enough space -> only the space warning" "" "$BV SIMPLEOS_FAKE_DISK=/=600000000000:500000000" "0 x -" \
    '[ "$(grep -c . $S/notify)" -eq 1 ] && grep -q "Not enough free space for a restore point: 500 MB free, at least 1 GB needed." $S/notify &&
     ! grep -qs "Details" $S/notify && ! grep -qs "Creating" $S/notify && ! grep -q -- "--create" '"$bt"'/ts.log'
hcase "$BU" "window: gigabytes rounded correctly" "" "$BV SIMPLEOS_FAKE_DISK=/=600000000000:1250000000 TS_MODE=space" "0 x -" \
    'grep -q ": 1.3 GB free, but Timeshift needs more for this one." $S/notify && ! grep -qs "0.0 GB" $S/notify &&
     [ "$(grep -c -- "-u critical" $S/notify)" -eq 1 ] && ! grep -qs "Details" $S/notify'
hcase "$BU" "window: other error -> only the log hint" "" "$BV TS_MODE=other" "0 x -" \
    '[ "$(grep -c -- "-u critical" $S/notify)" -eq 1 ] && grep -q "could not be created. Details: ~/.cache/simpleos-backup.log" $S/notify &&
     ! grep -qi "space" $S/notify'
# After an error message, reloading the list fails too: no second notification
hcase "$BU" "window: follow-up error without a second notification" "" "$BV SIMPLEOS_FAKE_DISK=/=600000000000:500000000 LIST_FAIL_FROM=2" "0 x -" \
    '[ "$(grep -c . $S/notify)" -eq 1 ] && grep -q "Not enough free space" $S/notify &&
     grep -q "further notification suppressed" '"$wt"'/home/.cache/simpleos-backup.log'
hcase "$BU" "window: timeshift reports a live system" "" "$BV TS_MODE=livecd" "0 x -" \
    'grep -q "Backups can only be created on an installed system." $S/notify && ! grep -qi "space" $S/notify'
hcase "$BU" "window: timeshift reports not enough space" "" "$BV TS_MODE=space" "0 x -" 'grep -q "Not enough free space" $S/notify'
rm -f "$TJ"
hcase "$BU" "first opening sets up timeshift" "" "$BV" "-" '[ -s '"$TJ"' ] && grep -q backup_device_uuid '"$TJ"
cp "$wt/pkexec-log" "$wt/mock/pkexec"
rm -rf "${bt:?}"

# ---- 5. Disk cleaner: scan without changes (exact sizes), cleanup with ONE pkexec call
for t in find du df sort tr cut stat; do [ -e "$wt/sys/$t" ] || ln -s "$(command -v $t)" "$wt/sys/$t"; done
ct=$(mktemp -d)
mkdir -p "$ct/apt/partial" "$ct/journal/abc" "$wt/home/.cache/thumbnails/large"
head -c 1000 /dev/zero > "$ct/apt/a.deb"; head -c 2500 /dev/zero > "$ct/apt/b.deb"; head -c 4000 /dev/zero > "$ct/apt/lock"
head -c 5000 /dev/zero > "$ct/journal/abc/system@0001-0002.journal"; head -c 3000 /dev/zero > "$ct/journal/abc/user-1000@0003.journal~"
head -c 7000 /dev/zero > "$ct/journal/abc/system@0004-0005.journal"; head -c 9000 /dev/zero > "$ct/journal/abc/system.journal"
touch -d '10 days ago' "$ct/journal/abc/system@0001-0002.journal" "$ct/journal/abc/user-1000@0003.journal~" "$ct/journal/abc/system.journal"
head -c 1234 /dev/zero > "$wt/home/.cache/thumbnails/large/x.png"
cat > "$wt/mock/apt-get" <<'MOCK'
#!/bin/sh
[ "$*" = "-s autoremove" ] && printf 'Reading package lists...\nRemv libold1 [1.0]\nRemv libold2 [2.0]\n'
exit 0
MOCK
printf '#!/bin/sh\ncase "$*" in *libold1*) printf "100\\n50\\n" ;; esac\n' > "$wt/mock/dpkg-query"
NB=$(printf '\302\240')
cat > "$wt/mock/flatpak" <<MOCK
#!/bin/sh
# (sizes only in English, #274: in French "1.2 Go" counted as 1 byte)
[ "\$LC_ALL" = C.UTF-8 ] || { printf 'org.gnome.Platform\t43\t900.0${NB}Mo\n'; exit 0; }
case "\$*" in
    "list --app --system --columns=runtime") echo "org.gnome.Platform/x86_64/45" ;;
    "list --app --system --columns=application") echo "org.example.App" ;;
    "list --runtime --system --columns=application,branch,size")
        printf 'org.gnome.Platform\t45\t1.0${NB}GB\norg.gnome.Platform\t43\t900.0${NB}MB\norg.gnome.Platform.Locale\t43\t10.0${NB}MB\n'
        printf 'org.freedesktop.Platform.GL.default\t23.08\t300.0${NB}MB\norg.gnome.Platform.Compat.i386\t45\t50.0${NB}MB\norg.example.App.Plugin\tstable\t5.0${NB}MB\n' ;;
esac
exit 0
MOCK
chmod 0755 "$wt/mock/apt-get" "$wt/mock/dpkg-query" "$wt/mock/flatpak"
CL=/usr/local/bin/simpleos-cleaner
CV="SIMPLEOS_CLEAN_APT=$ct/apt SIMPLEOS_CLEAN_JOURNAL=$ct/journal"
hcase "$CL --scan" "scan: exact sizes" "" "$CV" "" \
    '[ "$(cat $S/out)" = "$(printf "apt-cache\t3500\t2\tDownloaded package files\nautoremove\t153600\t2\tPackages no longer needed\nflatpak\t910000000\t2\tUnused Flatpak runtimes\njournal\t8000\t2\tSystem logs older than 7 days\nthumbnails\t1234\t1\tThumbnail cache")" ] &&
     [ ! -e $S/pkexec ]'
hcase "$CL --dry-run" "dry run: total, nothing deleted" "" "$CV" "" \
    'grep -q "^Would free in total  *910.2 MB" $S/out && grep -q "^Unused Flatpak runtimes  *910.0 MB  (2)" $S/out &&
     [ -e '"$ct"'/apt/a.deb ] && [ -e '"$wt"'/home/.cache/thumbnails/large/x.png ] && [ ! -e $S/pkexec ]'
hcase "$CL --clean all" "clean everything: one pkexec call + thumbnails" "" "$CV" "" \
    'grep -qx "/usr/local/sbin/simpleos-cleaner-helper --apt-cache --autoremove --flatpak --journal" $S/pkexec &&
     [ "$(grep -c . $S/pkexec)" -eq 1 ] && [ ! -e '"$wt"'/home/.cache/thumbnails/large/x.png ] && grep -q "freed" $S/notify'
head -c 1234 /dev/zero > "$wt/home/.cache/thumbnails/x.png"
hcase "$CL --clean thumbnails" "thumbnails only: no password" "" "$CV" "" '[ ! -e $S/pkexec ] && [ ! -e '"$wt"'/home/.cache/thumbnails/x.png ]'
hcase "$CL --clean journal" "password cancelled" "" "$CV PKEXEC_RC=126" "" 'grep -q "No password entered" $S/notify'
hcase "$CL --clean journal" "helper fails -> exactly one notification" "" "$CV PKEXEC_RC=1" "" \
    '[ "$(grep -c . $S/notify)" -eq 1 ] && grep -q "could not be cleaned (.* freed)" $S/notify && ! grep -qs "Done" $S/notify'
check "Cleaner: unknown item accepted" "! $CL --clean everything-else >/dev/null 2>&1"
head -c 1234 /dev/zero > "$wt/home/.cache/thumbnails/y.png"
hcase "$CL" "window: overview + single item" "" "$CV" "1 0 -" \
    '[ "$(row 0 1)" = "Clean everything  910.2 MB" ] && [ "$(row 0 2)" = "Downloaded package files  3.5 kB" ] &&
     [ "$(row 0 7)" = "Disk usage" ] && [ "$(row 1 1)" = "Clean up – free 3.5 kB" ] &&
     grep -qx "/usr/local/sbin/simpleos-cleaner-helper --apt-cache" $S/pkexec'
hcase "$CL" "window: cancel" "" "$CV" "0 1 -" '[ ! -e $S/pkexec ]'
hcase "$CL" "window: disk usage" "" "$CV" "6 -" 'grep -q "Disk usage" $S/rofi.args && grep -q " free of " $S/rofi.args'
CH=/usr/local/sbin/simpleos-cleaner-helper
check "Cleaner helper: call without an action accepted" "! $CH >/dev/null 2>&1"
check "Cleaner helper: foreign action accepted" "! $CH --apt-cache --rm-rf >/dev/null 2>&1"
rm -f "$wt/mock/apt-get" "$wt/mock/dpkg-query" "$wt/mock/flatpak"
rm -rf "${ct:?}" "$wt/home/.cache/thumbnails"
# #249: what installs packages or works on a restore point runs again under a block inhibitor (shutdown, sleep, lid);
# quick actions do not, and a run already under it does not start a second one. The mock records the call.
ih=$(mktemp -d)
# "… true" = the helper's question whether logind gives inhibitors at all (#271; IH_RC=1: no)
printf '#!/bin/sh\ncase "$*" in *" true") exit "${IH_RC:-0}" ;; esac\necho "$*" >> "%s/calls"\n' "$ih" > "$ih/inhibit"; chmod 0755 "$ih/inhibit"
irun() { rm -f "$ih/calls"; env SIMPLEOS_TEST_INHIBIT="$ih/inhibit" "$@" >/dev/null 2>&1; }
check "simpleos-system-setup --upgrade: not under a block inhibitor – Shut down can cut dpkg off (#249)" \
      "irun SIMPLEOS_SETUP_DRYRUN=1 /usr/local/sbin/simpleos-system-setup --upgrade &&
       [ \"\$(cat $ih/calls)\" = '--what=shutdown:sleep:handle-lid-switch --who=Simple OS --why=Installing software --mode=block /usr/local/sbin/simpleos-system-setup --upgrade' ]"
check "simpleos-system-setup: --drivers or the wizard's choices not under the block inhibitor (#249)" \
      "irun SIMPLEOS_SETUP_DRYRUN=1 /usr/local/sbin/simpleos-system-setup --drivers intel-microcode &&
       grep -q -- '--mode=block /usr/local/sbin/simpleos-system-setup --drivers intel-microcode\$' $ih/calls &&
       irun SIMPLEOS_SETUP_DRYRUN=1 /usr/local/sbin/simpleos-system-setup --browser chromium --office none &&
       grep -q -- '--mode=block /usr/local/sbin/simpleos-system-setup --browser chromium --office none\$' $ih/calls"
# the test after each run (#271: irun starts with an empty $ih/calls – one test at the end saw only the last run)
for a in --refresh --repos "--firewall on" "--keyboard de" "--upgrade|SIMPLEOS_INHIBITED=1"; do
    check "simpleos-system-setup ${a%%|*}: under the inhibitor, or a second one inside the first (#249)" \
          "irun SIMPLEOS_SETUP_DRYRUN=1 SIMPLEOS_SETUP_ARGCHECK=1 $(case "$a" in *"|"*) echo "${a#*|}" ;; esac) /usr/local/sbin/simpleos-system-setup ${a%%|*} &&
           [ ! -e $ih/calls ]"
done
# #271: logind can't be asked (restarting, D-Bus down) – the helper works without the inhibitor instead of ending
check "simpleos-system-setup: does nothing when no inhibitor can be taken (#271)" \
      "irun IH_RC=1 SIMPLEOS_SETUP_DRYRUN=1 SIMPLEOS_SETUP_ARGCHECK=1 /usr/local/sbin/simpleos-system-setup --upgrade && [ ! -e $ih/calls ]"
check "simpleos-backup-helper: does nothing when no inhibitor can be taken (#271)" \
      "env IH_RC=1 SIMPLEOS_TEST_INHIBIT=$ih/inhibit $BH --restore not-a-name > $ih/out 2>&1; [ ! -e $ih/calls ] && [ -s $ih/out ]"
check "simpleos-backup-helper --restore/--create: not under a block inhibitor (#249)" \
      "irun $BH --restore 2026-01-01_10-00-00 && grep -qx -- '--what=shutdown:sleep:handle-lid-switch --who=Simple OS --why=Working on a restore point --mode=block $BH --restore 2026-01-01_10-00-00' $ih/calls &&
       irun $BH --create Test && grep -q -- '--mode=block $BH --create Test\$' $ih/calls"
check "simpleos-backup-helper --list: under the inhibitor (#249)" "irun $BH --auto status; [ ! -e $ih/calls ]"
rm -rf "${ih:?}"
