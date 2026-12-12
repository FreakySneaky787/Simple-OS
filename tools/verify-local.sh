#!/usr/bin/env bash
# Simple OS – run the verify hook (tests/verify/, normally the last step of ./build_iso.sh) without building an ISO.
#
#   tools/verify-local.sh [--baseline REF] [--rebuild]
#
# Runs the hook of the working tree (tracked and new files, not ignored ones) in a Podman image made from the chroot
# of the last ISO build (build/chroot), with config/includes.chroot copied over it – about 3 minutes instead of a
# build. Prints the failed checks. --baseline REF runs the hook of REF (a commit, e.g. HEAD) the same way and shows only
# what differs: "new" failures came with your change, "gone" ones it fixed. Exit 0 = no new failure (with --baseline)
# or no failure at all. --rebuild makes the image again from build/chroot (after a new ISO build).
# Logs: build/verify-local/{current,baseline}.log.
#
# The hooks an update runs again ("Re-run on Simple OS updates": 00 07 09 10 11 14 17) run first, from the tree.
# Limits: the image is the last build's, not the new one – a check of something only another hook or a new package
# would put there fails here, and these always fail because the edition package is not rebuilt and the container has
# no EFI: "edition: …" (3 checks) and "Secure Boot: …" (2). Do not run two at once: once, under load, the hook died
# with a shell syntax error that never came back without load.
set -euo pipefail
cd "$(dirname "$0")/.."
IMAGE=localhost/simpleos-verify
baseline='' rebuild=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --baseline) baseline=${2:?--baseline needs a commit}; shift 2 ;;
        --rebuild) rebuild=1; shift ;;
        *) sed -n '2,10s/^# \{0,1\}//p' "$0" >&2; exit 2 ;;
    esac
done
[[ -z $baseline ]] || git rev-parse --verify -q "$baseline^{commit}" >/dev/null || { echo "verify-local: no commit $baseline" >&2; exit 2; }

if [[ $rebuild == 1 ]] || ! podman image exists "$IMAGE"; then
    [[ -d build/chroot/usr/local ]] || { echo "verify-local: build/chroot missing – build an ISO once (./build_iso.sh)" >&2; exit 1; }
    echo "verify-local: making $IMAGE from build/chroot (once, a few minutes)…" >&2
    tar -c --ignore-failed-read -C build/chroot . 2>/dev/null | podman import -q - "$IMAGE" >/dev/null
fi

out=build/verify-local
mkdir -p "$out"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# run NAME: hook of the tree in $work/NAME -> $out/NAME.log, failed checks sorted in $work/NAME.fail
run() {
    local tree=$work/$1
    if [[ -d $tree/tests/verify ]]; then
        cat "$tree"/tests/verify/[0-9][0-9]-*.sh > "$tree/hook"
    else  # up to 1.2.3's split (#222) the hook was one file
        cp "$tree/config/hooks/live/99_verify_simpleos.hook.chroot" "$tree/hook"
    fi
    sed -i 's/^set -e$/set +e/' "$tree/hook"   # go on after a failed command, report every check
    podman run --rm --network=none -v "$tree:/src:ro,Z" "$IMAGE" /bin/sh -c '
        cp -a /src/config/includes.chroot/. / 2>/dev/null
        for h in /src/config/hooks/live/*.hook.chroot; do   # the hooks an update runs again (idempotent, HOOK_MARK)
            grep -q "Re-run on Simple OS updates" "$h" && sh "$h" >/dev/null 2>&1
        done
        find /usr/local -name __pycache__ -prune -exec rm -rf {} + 2>/dev/null
        cd /tmp && timeout 1200 sh /src/hook' > "$out/$1.log" 2>&1 || true
    grep -a '^SIMPLEOS VERIFY FAILED' "$out/$1.log" | sort > "$work/$1.fail" || true
}

mkdir "$work/current"
git ls-files -co --exclude-standard -z | tar -c --null -T - | tar -x -C "$work/current"
run current
if [[ -z $baseline ]]; then
    cat "$work/current.fail"
    echo "verify-local: $(wc -l < "$work/current.fail") failed (5 are expected here, see the top of this script); log $out/current.log" >&2
    [[ ! -s $work/current.fail ]]
    exit
fi

mkdir "$work/baseline"
git archive "$baseline" | tar -x -C "$work/baseline"
run baseline
new=$(comm -13 "$work/baseline.fail" "$work/current.fail")
gone=$(comm -23 "$work/baseline.fail" "$work/current.fail")
[[ -z $new ]] || printf 'new:  %s\n' "${new//$'\n'/$'\n'new:  }"
[[ -z $gone ]] || printf 'gone: %s\n' "${gone//$'\n'/$'\n'gone: }"
echo "verify-local: $(wc -l < "$work/current.fail") failed now, $(wc -l < "$work/baseline.fail") at $baseline; logs in $out/" >&2
[[ -z $new ]]
