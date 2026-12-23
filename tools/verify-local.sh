#!/usr/bin/env bash
# Simple OS – run the verify hook (tests/verify/, normally the last step of ./build_iso.sh) without building an ISO.
#
#   tools/verify-local.sh [--baseline REF] [--rebuild] [--serial] [--part NN ...]
#
# Runs the hook of the working tree (tracked and new files, not ignored ones) in a Podman image made from the chroot
# of the last ISO build (build/chroot), with config/includes.chroot copied over it – a few minutes instead of a
# build. The parts run in four containers at the same time; --serial: one after the other in one, as in the build. Prints the failed checks. --baseline REF runs the hook of REF (a commit, e.g. HEAD) the same way and shows only
# what differs: "new" failures came with your change, "gone" ones it fixed. Exit 0 = no new failure (with --baseline)
# or no failure at all. --rebuild makes the image again from build/chroot (after a new ISO build). --part NN (more than
# once for several) runs only those parts of tests/verify/ with 00-head, 01-sandbox and 99-end – seconds instead of minutes; each
# part sets up its own sandbox (#222).
# Logs: build/verify-local/{current,baseline}.log, the checks that passed in {current,baseline}.passed; with --baseline
# also the checks that passed at REF and do not run any more ("not run any more").
#
# The hooks an update runs again ("Re-run on Simple OS updates": 00 03 07 09 10 11 14 17 18) run first, from the tree.
# Limits: the image is the last build's, not the new one – a check of something only another hook or a new package
# would put there fails here ("edition: …" when a file of the update package is new). The checks named in EXPECTED
# fail here and are only counted: the .deb files of the boot loader are not in the chroot any more, and the package
# simpleos in the image is the last build's. It says so when build/chroot is newer than the image. Do not start it
# twice at once: both write the same logs.
set -euo pipefail
cd "$(dirname "$0")/.."
. tools/lib.sh   # osr_value
# one image per Debian: the one of 1.x (Debian 12) stays when this one is made
IMAGE=localhost/simpleos-verify-$(osr_value VERSION_CODENAME config/includes.chroot/usr/lib/os-release)
EXPECTED='^SIMPLEOS VERIFY FAILED: (Secure Boot: (shim/signed GRUB missing|simpleos-grub-install does not set )|edition: files in the image differ from the package simpleos|edition: /etc/skel/[^ ]+ not in skel\.history|package simpleos: )'
# which build an image is from: the chroot's package database, written once per build
chroot_id() { stat -c %Y build/chroot/var/lib/dpkg/status 2>/dev/null || echo none; }
baseline='' rebuild=0 parts=() JOBS=4
while [[ $# -gt 0 ]]; do
    case "$1" in
        --baseline) baseline=${2:?--baseline needs a commit}; shift 2 ;;
        --rebuild) rebuild=1; shift ;;
        --serial) JOBS=1; shift ;;
        --part) [[ ${2:-} =~ ^[0-9][0-9]$ ]] || { echo "verify-local: --part needs a number like 35" >&2; exit 2; }
                parts+=("$2"); shift 2 ;;
        *) sed -n '2,10s/^# \{0,1\}//p' "$0" >&2; exit 2 ;;
    esac
done
[[ -z $baseline ]] || git rev-parse --verify -q "$baseline^{commit}" >/dev/null || { echo "verify-local: no commit $baseline" >&2; exit 2; }

if [[ $rebuild == 1 ]] || ! podman image exists "$IMAGE"; then
    [[ -d build/chroot/usr/local ]] || { echo "verify-local: build/chroot missing – build an ISO once (./build_iso.sh)" >&2; exit 1; }
    echo "verify-local: making $IMAGE from build/chroot (once, a few minutes)…" >&2
    # root's files are yours in build/chroot (build_iso.sh): root's again (#273: four security checks failed here)
    tar -c --ignore-failed-read --owner=0 --group=0 --numeric-owner -C build/chroot . 2>/dev/null |
        podman import -q --change "LABEL simpleos.chroot=$(chroot_id)" - "$IMAGE" >/dev/null
elif [[ -d build/chroot/usr/local && $(podman image inspect -f '{{index .Labels "simpleos.chroot"}}' "$IMAGE") != "$(chroot_id)" ]]; then
    echo "verify-local: $IMAGE is not from the ISO build in build/chroot – run once with --rebuild" >&2
fi

out=build/verify-local
mkdir -p "$out"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# check names without what changes from run to run: temp paths, the stderr line of a GUI self-test
norm() { sed -E 's#/tmp/(simpleos-verify\.[^/ ]+/)?tmp\.[A-Za-z0-9]+#/tmp/T#g; s/(GUI self-test \(Broadway\) exit [0-9]+) – .*/\1/'; }
# run NAME: the checks of the tree in $work/NAME -> $out/NAME.log, failed ones sorted in $work/NAME.fail, passed ones in
# $out/NAME.passed. The parts share nothing (#222: each makes its own sandbox), so they run in $JOBS containers at the
# same time – most checks wait, they do not compute. --serial: one container, one hook, as in the build.
run() {
    local tree=$work/$1 n f files=() p
    if [[ -d $tree/tests/verify ]]; then
        if [[ ${#parts[@]} -gt 0 ]]; then
            for p in "${parts[@]}"; do
                f=$(echo "$tree"/tests/verify/"$p"-*.sh)
                [[ -e $f ]] || { echo "verify-local: no part $p in $1" >&2; exit 2; }
                files+=("$f")
            done
        else
            files=("$tree"/tests/verify/0[5-9]-*.sh "$tree"/tests/verify/[1-8][0-9]-*.sh "$tree"/tests/verify/9[0-8]-*.sh)
            files=($(ls "${files[@]}" 2>/dev/null))
        fi
        n=$((${#files[@]} < JOBS ? ${#files[@]} : JOBS))
        # the longest parts first, each to the job with the fewest lines so far; within a job in name order
        wc -l "${files[@]}" | grep -v ' total$' | sort -rn | awk -v n="$n" '
            { j = 1; for (i = 2; i <= n; i++) if (load[i] < load[j]) j = i; load[j] += $1; print j, $2 }' | sort > "$work/$1.jobs"
        for ((p = 1; p <= n; p++)); do
            mapfile -t files < <(sed -n "s/^$p //p" "$work/$1.jobs")
            cat "$tree"/tests/verify/0[0-4]-*.sh "${files[@]}" "$tree"/tests/verify/99-*.sh > "$tree/hook.$p"
        done
    else  # up to 1.2.3's split (#222) the hook was one file
        n=1
        cp "$tree/config/hooks/live/99_verify_simpleos.hook.chroot" "$tree/hook.1"
    fi
    # name the checks that pass too: a check that no longer runs at all shows up in the comparison (#222)
    # (two forms of check(): up to 1.2.3's review it printed $1, since then the name kept in _cn)
    sed -i -e 's/^\(check() { if ! eval "\$2"; then echo "SIMPLEOS VERIFY FAILED: \$1" >&2; fail=1;\) fi; }$/\1 else echo "SIMPLEOS VERIFY PASSED: $1" >\&2; fi; }/' \
           -e 's/^\(check() { _cn=\$1; if ! eval "\$2"; then echo "SIMPLEOS VERIFY FAILED: \$_cn" >&2; fail=1;\) fi; }$/\1 else echo "SIMPLEOS VERIFY PASSED: $_cn" >\&2; fi; }/' "$tree"/hook.*
    for ((p = 1; p <= n; p++)); do job "$1" "$p" & done
    wait
    cat "$work/$1".[0-9]*.log > "$out/$1.log"
    grep -ah '^SIMPLEOS VERIFY FAILED' "$work/$1".[0-9]*.log "$work/$1".[0-9]*.end | grep -vE "$EXPECTED" | sort -u > "$work/$1.fail" || true
    grep -a '^SIMPLEOS VERIFY PASSED' "$out/$1.log" | sed 's/ PASSED: / /' | norm | sort -u > "$out/$1.passed" || true
}
# job NAME N: hook N of the tree NAME -> $work/NAME.N.log; how it ended -> $work/NAME.N.end
job() {
    local tree=$work/$1 log=$work/$1.$2.log end=$work/$1.$2.end
    : > "$end"
    # First as in the build, with "set -e": a command outside check() that fails ends the build there. Then (or for an old
    # hook that would not say so) without it, to go on and report every check
    if grep -q '^verify_done=1$' "$tree/hook.$2"; then
        container "$tree" "$2" "$log"
        grep -a 'VERIFY FAILED: the hook stopped early' "$log" > "$end" || true
    fi
    if [[ -s $end ]] || ! grep -q '^verify_done=1$' "$tree/hook.$2"; then
        [[ ! -s $end ]] || cp "$log" "$out/$1.$2.early.log"
        sed -i 's/^set -e$/set +e/' "$tree/hook.$2"
        container "$tree" "$2" "$log"
    fi
    grep -qaE '^verify-local: hook exit [01]$' "$log" || echo "SIMPLEOS VERIFY FAILED: the hook of $1 (job $2) did not reach its end" >> "$end"
}
# container TREE N LOG: TREE/hook.N in the image -> LOG
container() {
    podman run --rm --network=none -v "$1:/src:ro,z" "$IMAGE" /bin/sh -c '
        # the modes hook 01 gives the sudoers files (git keeps no 0440; the hook is not run again here)
        sudo_modes=$(stat -c "%a %n" /etc/sudoers.d/* 2>/dev/null)
        chown -R 1000:1000 /home/simple; chown root:polkitd /etc/polkit-1/rules.d
        rm -rf /usr/local/bin /usr/local/sbin /usr/local/lib/simpleos   # only our own files: a deleted one is gone
        # what the hook of the last build left behind: with it here, the check for that in 99-end sees nothing new and
        # only the ISO build fails (2026-12-22: fastfetch, NetworkManager)
        rm -rf /tmp/* /tmp/.[!.]* /run/samba /root/.cache /root/.config/pulse /root/.local/share/flatpak /var/lib/NetworkManager/*
        cp -a /src/config/includes.chroot/. / 2>/dev/null
        printf "%s\n" "$sudo_modes" | while read -r m f; do [ -e "$f" ] && chmod "$m" "$f"; done
        for h in /src/config/hooks/live/*.hook.chroot; do   # the hooks an update runs again (idempotent, HOOK_MARK)
            grep -q "Re-run on Simple OS updates" "$h" || continue
            install -m 0755 "$h" /usr/share/simpleos/edition/hooks/   # as tools/build_deb.sh puts them into the package
            sh "$h" >/dev/null 2>&1
        done
        find /usr/local -name __pycache__ -prune -exec rm -rf {} + 2>/dev/null
        cd /tmp || exit; timeout 1200 sh /src/hook.'"$2"'; echo "verify-local: hook exit $?"' > "$3" 2>&1 || true
}

mkdir "$work/current"
git ls-files -co --exclude-standard -z | tar -c --null -T - | tar -x -C "$work/current"
run current
if [[ -z $baseline ]]; then
    cat "$work/current.fail"
    echo "verify-local: $(wc -l < "$work/current.fail") failed, $(grep -caE "$EXPECTED" "$out/current.log") more as expected here (EXPECTED in this script); log $out/current.log" >&2
    [[ ! -s $work/current.fail ]]
    exit
fi

mkdir "$work/baseline"
git archive "$baseline" | tar -x -C "$work/baseline"
run baseline
new=$(comm -13 "$work/baseline.fail" "$work/current.fail")
gone=$(comm -23 "$work/baseline.fail" "$work/current.fail")
# passed at REF, now neither passed nor failed: the check was removed or no longer reached
sed 's/ FAILED: / /' "$work/current.fail" | norm | sort - "$out/current.passed" > "$work/current.ran"
lost=$(comm -23 "$out/baseline.passed" "$work/current.ran")
[[ -z $new ]] || printf 'new:  %s\n' "${new//$'\n'/$'\n'new:  }"
[[ -z $gone ]] || printf 'gone: %s\n' "${gone//$'\n'/$'\n'gone: }"
[[ -z $lost ]] || printf 'not run any more: %s\n' "${lost//$'\n'/$'\n'not run any more: }"
echo "verify-local: $(wc -l < "$work/current.fail") failed now, $(wc -l < "$work/baseline.fail") at $baseline; logs in $out/" >&2
[[ -z $new ]]
