#!/usr/bin/env bash
# Simple OS – run the verify hook (tests/verify/, normally the last step of ./build_iso.sh) without building an ISO.
#
#   tools/verify-local.sh [--baseline REF] [--rebuild] [--part NN ...]
#
# Runs the hook of the working tree (tracked and new files, not ignored ones) in a Podman image made from the chroot
# of the last ISO build (build/chroot), with config/includes.chroot copied over it – about 3 minutes instead of a
# build. Prints the failed checks. --baseline REF runs the hook of REF (a commit, e.g. HEAD) the same way and shows only
# what differs: "new" failures came with your change, "gone" ones it fixed. Exit 0 = no new failure (with --baseline)
# or no failure at all. --rebuild makes the image again from build/chroot (after a new ISO build). --part NN (more than
# once for several) runs only those parts of tests/verify/ with 00-head, 01-sandbox and 99-end – seconds instead of minutes; each
# part sets up its own sandbox (#222).
# Logs: build/verify-local/{current,baseline}.log, the checks that passed in {current,baseline}.passed; with --baseline
# also the checks that passed at REF and do not run any more ("not run any more").
#
# The hooks an update runs again ("Re-run on Simple OS updates": 00 07 09 10 11 14 17 18) run first, from the tree.
# Limits: the image is the last build's, not the new one – a check of something only another hook or a new package
# would put there fails here ("edition: …" when a file of the update package is new). The checks named in EXPECTED
# fail here and are only counted: the .deb files of the boot loader are not in the chroot any more, and the package
# simpleos in the image is the last build's. It says so when build/chroot is newer than the image. Do not run two at
# once: once, under load, the hook died with a shell syntax error that never came back without load.
set -euo pipefail
cd "$(dirname "$0")/.."
IMAGE=localhost/simpleos-verify
EXPECTED='^SIMPLEOS VERIFY FAILED: (Secure Boot: (shim/signed GRUB missing|simpleos-grub-install does not set )|edition: files in the image differ from the package simpleos)'
# which build an image is from: the chroot's package database, written once per build
chroot_id() { stat -c %Y build/chroot/var/lib/dpkg/status 2>/dev/null || echo none; }
baseline='' rebuild=0 parts=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --baseline) baseline=${2:?--baseline needs a commit}; shift 2 ;;
        --rebuild) rebuild=1; shift ;;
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
# run NAME: hook of the tree in $work/NAME -> $out/NAME.log, failed checks sorted in $work/NAME.fail
run() {
    local tree=$work/$1
    if [[ -d $tree/tests/verify ]] && [[ ${#parts[@]} -gt 0 ]]; then
        local f=("$tree"/tests/verify/0[0-4]-*.sh) p
        for p in "${parts[@]}"; do
            [[ -e $(echo "$tree"/tests/verify/"$p"-*.sh) ]] || { echo "verify-local: no part $p in $1" >&2; exit 2; }
            f+=("$tree"/tests/verify/"$p"-*.sh)
        done
        cat "${f[@]}" "$tree"/tests/verify/99-*.sh > "$tree/hook"
    elif [[ -d $tree/tests/verify ]]; then
        cat "$tree"/tests/verify/[0-9][0-9]-*.sh > "$tree/hook"
    else  # up to 1.2.3's split (#222) the hook was one file
        cp "$tree/config/hooks/live/99_verify_simpleos.hook.chroot" "$tree/hook"
    fi
    # name the checks that pass too: a check that no longer runs at all shows up in the comparison (#222)
    # (two forms of check(): up to 1.2.3's review it printed $1, since then the name kept in _cn)
    sed -i -e 's/^\(check() { if ! eval "\$2"; then echo "SIMPLEOS VERIFY FAILED: \$1" >&2; fail=1;\) fi; }$/\1 else echo "SIMPLEOS VERIFY PASSED: $1" >\&2; fi; }/' \
           -e 's/^\(check() { _cn=\$1; if ! eval "\$2"; then echo "SIMPLEOS VERIFY FAILED: \$_cn" >&2; fail=1;\) fi; }$/\1 else echo "SIMPLEOS VERIFY PASSED: $_cn" >\&2; fi; }/' "$tree/hook"
    # First as in the build, with "set -e": a command outside check() that fails ends the build there. Then (or for an old
    # hook that would not say so) without it, to go on and report every check
    local early=''
    if grep -q '^verify_done=1$' "$tree/hook"; then
        container "$1" "$tree"
        early=$(grep -a 'VERIFY FAILED: the hook stopped early' "$out/$1.log" || true)
    fi
    if [[ -n $early ]] || ! grep -q '^verify_done=1$' "$tree/hook"; then
        [[ -z $early ]] || cp "$out/$1.log" "$out/$1.early.log"
        sed -i 's/^set -e$/set +e/' "$tree/hook"
        container "$1" "$tree"
    fi
    {   [[ -z $early ]] || echo "$early"
        grep -a '^SIMPLEOS VERIFY FAILED' "$out/$1.log" | grep -vE "$EXPECTED" || true
        grep -qaE '^verify-local: hook exit [01]$' "$out/$1.log" || echo "SIMPLEOS VERIFY FAILED: the hook of $1 did not reach its end"
    } | sort > "$work/$1.fail"
    grep -a '^SIMPLEOS VERIFY PASSED' "$out/$1.log" | sed 's/ PASSED: / /' | norm | sort > "$out/$1.passed" || true
}
# container NAME TREE: TREE/hook in the image -> $out/NAME.log
container() {
    podman run --rm --network=none -v "$2:/src:ro,Z" "$IMAGE" /bin/sh -c '
        # the modes hook 01 gives the sudoers files (git keeps no 0440; the hook is not run again here)
        sudo_modes=$(stat -c "%a %n" /etc/sudoers.d/* 2>/dev/null)
        chown -R 1000:1000 /home/simple; chown polkitd /etc/polkit-1/rules.d
        rm -rf /usr/local/bin /usr/local/sbin /usr/local/lib/simpleos   # only our own files: a deleted one is gone
        cp -a /src/config/includes.chroot/. / 2>/dev/null
        printf "%s\n" "$sudo_modes" | while read -r m f; do [ -e "$f" ] && chmod "$m" "$f"; done
        for h in /src/config/hooks/live/*.hook.chroot; do   # the hooks an update runs again (idempotent, HOOK_MARK)
            grep -q "Re-run on Simple OS updates" "$h" && sh "$h" >/dev/null 2>&1
        done
        find /usr/local -name __pycache__ -prune -exec rm -rf {} + 2>/dev/null
        cd /tmp || exit; timeout 1200 sh /src/hook; echo "verify-local: hook exit $?"' > "$out/$1.log" 2>&1 || true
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
