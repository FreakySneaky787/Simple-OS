#!/usr/bin/env bash
# Simple OS – build the ISO.
#   ./build_iso.sh                 build the ISO -> output/Simple-OS.iso (privileged container: sudo asks once, at the start)
#   ./build_iso.sh --test          the same, but failed checks of the verify hook are listed instead of ending the build
#                                  -> output/Simple-OS-test.iso; tools/release.sh never publishes it
#   ./build_iso.sh --config-only   only generate the live-build configuration in build/config (without sudo, for checking)
#                                  – also builds the edition package "simpleos" and output/repo (tools/build_deb.sh)
#
# The source is config/ (never modified). The build happens in build/: the freshly copied
# configuration, all live-build intermediates and build.log end up there.
set -euo pipefail
cd "$(dirname "$0")"

# Which commit is this build made from, and were config/ and tools/ clean? tools/release.sh publish refuses an ISO that
# was built from uncommitted files or from another commit than the one it tags (recorded now, checked again after the
# build). Only config/ and tools/ count: a commit of README/ROADMAP during the build moved HEAD and marked the 1.0.5
# build dirty (#72). --no-optional-locks: as root (sudo ./build_iso.sh) git must not rewrite the user's .git/index.
. tools/lib.sh   # BUILT_FROM
SUITE=$(osr_value VERSION_CODENAME config/includes.chroot/usr/lib/os-release)   # the Debian underneath, e.g. trixie
IMAGE="simple-os-builder-$SUITE"   # one per Debian: a build of 1.x (Debian 12) and one of 2.x do not replace each other's
uncommitted() { [[ -n "$(git --no-optional-locks status --porcelain -- "${BUILT_FROM[@]}" 2>/dev/null)" ]]; }
START_COMMIT=$(git rev-parse HEAD 2>/dev/null || echo unknown)
START_DIRTY=0
uncommitted && START_DIRTY=1
# The build runs privileged as root and writes build/ and output/ as root: they go back to the person who started it
# – also with "sudo ./build_iso.sh" (id -u is 0 then; up to 1.0.5 output/repo stayed root's and
# "./tools/release.sh sign" failed, #71)
OWNER="${SUDO_UID:-$(id -u)}:${SUDO_GID:-$(id -g)}"
TEST=0
case "${1:-}" in
    "")            CONFIG_ONLY=0; CONTAINER_CMD="${CONTAINER_CMD:-sudo podman}"; RUN_OPTS=(--privileged) ;;
    --test)        CONFIG_ONLY=0; CONTAINER_CMD="${CONTAINER_CMD:-sudo podman}"; RUN_OPTS=(--privileged -e SIMPLEOS_VERIFY=report); TEST=1 ;;
    --config-only) CONFIG_ONLY=1; CONTAINER_CMD="${CONTAINER_CMD:-podman}";      RUN_OPTS=() ;;
    *) echo "Usage: $0 [--test|--config-only]" >&2; exit 2 ;;
esac

$CONTAINER_CMD build -t "$IMAGE" -f Containerfile .
mkdir -p build output
# The privileged build writes into build/ and output/ as root. The container gives them back itself when it ends
# (also after a failed build, see STEPS) – so the steps after the build need no sudo: an hour later sudo has
# forgotten the password and asked again at the very end, with nobody at the computer. Here only a fallback if root
# files are left anyway (container killed; or the whole script run with "sudo ./build_iso.sh": then this is root and
# asks nothing): otherwise the next call (also --config-only, which runs rootless) aborts with "operation not permitted".
if [[ $CONFIG_ONLY == 0 ]]; then
    trap 'if [[ -n "$(find build output ! -user "${OWNER%%:*}" -print -quit 2>/dev/null)" ]]; then
              sudo chown -R "$OWNER" build output 2>/dev/null || true; fi' EXIT
fi

# A fresh copy of the source configuration; lb clean --purge also removes the stage marker .build/config,
# so lb config (tools/lb_config.sh) must run after it and right before lb build.
# Python bytecode (__pycache__, *.pyc from local syntax checks) does not belong in the image – cp -a would take it along.
PREPARE='rm -rf config && cp -a ../config config && find config -name __pycache__ -prune -exec rm -rf {} + && find config -name "*.pyc" -delete'
if [[ $CONFIG_ONLY == 1 ]]; then
    STEPS="$PREPARE && ../tools/lb_config.sh"
else
    STEPS="trap 'grep -q \" /project/build/chroot/\" /proc/mounts || chown -R $OWNER /project/build /project/output 2>/dev/null || true' EXIT; $PREPARE && lb clean --purge && ../tools/lb_config.sh && { lb build 2>&1 | tee build.log; exit \${PIPESTATUS[0]}; }"
fi
# A git worktree (e.g. ~/simple-os-next): its .git is only a pointer to the main repository's .git. Without that
# directory in the container, tools/managed_history.py finds no history – the edition package would know only the
# current version of every /etc/skel and /etc file, and updates would treat older unchanged copies as changed by the
# user (no new menu entries …). Mount it read-only at the same path.
if [[ -f .git ]]; then
    common=$(git -c safe.directory='*' rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)
    [[ -n "$common" && -d "$common" ]] && RUN_OPTS+=(--security-opt label=disable -v "$common:$common:ro")
fi
$CONTAINER_CMD run --rm "${RUN_OPTS[@]}" -v "$PWD":/project:Z -w /project/build "$IMAGE" bash -euc "$STEPS"

if [[ $CONFIG_ONLY == 1 ]]; then
    echo "Configuration created in $PWD/build/config"
    exit 0
fi

ISO=$(ls -t build/*.iso 2>/dev/null | head -n1 || true)
if [[ -z "$ISO" ]]; then
    echo "Error: no ISO found – see build/build.log" >&2
    exit 1
fi
# The network went away during the build (2026-11-22: DNS failed after the verify hook): apt's last "update" in the
# image fails with only a warning, and the ISO ships without package lists (/var/lib/apt/lists, 166 MB, and the
# AppStream catalog) – language packs in the installer and Gaming Support would fail. Never hand out such an ISO.
# The last two: a server that answers with an error (503, a mirror in the middle of its update; #274).
NET_FAIL="Temporary failure resolving|Could not resolve|Could not connect to|Network is unreachable|Connection timed out|Failed to fetch|Some index files failed to download"
if grep -qE "$NET_FAIL" build/build.log; then
    echo "Error: downloads failed during the build (network?) – the ISO would lack apt's package lists." >&2
    grep -E "$NET_FAIL" build/build.log | sort | uniq -c | head -n 5 >&2
    echo "The ISO stays in $ISO (not moved to output/). Check the internet connection and build again." >&2
    exit 1
fi
# … and look at the result itself, whatever the log says: the lists of Debian and its security updates are in the image
for l in "deb.debian.org_debian_dists_${SUITE}_main" "security.debian.org_dists_${SUITE}-security_main"; do
    if ! ls "build/chroot/var/lib/apt/lists/${l}_binary-amd64_Packages"* >/dev/null 2>&1; then
        echo "Error: apt's package list $l is missing in the image. The ISO stays in $ISO (not moved to output/)." >&2
        exit 1
    fi
done
# The verify hook (tests/verify/, the last chroot hook) ends with this line; its exit code alone was trusted – a hook
# file cut short before 99-end.sh passed without a check (#265). A test build has a line of its own
NAME=Simple-OS verified='Simple OS verify: OK'
if [[ $TEST == 1 ]]; then NAME=Simple-OS-test verified='Simple OS verify: finished (test build)'; fi
if ! grep -qxF "$verified" build/build.log; then
    echo "Error: the verify hook did not finish ('$verified' missing in build/build.log)." >&2
    echo "The ISO stays in $ISO (not moved to output/)." >&2
    exit 1
fi
mv "$ISO" "output/$NAME.iso"

# For the download: checksum (only the file name in it, so "sha256sum -c" works in the download folder) and the
# package list with exact versions – it leads to the source code of every package (snapshot.debian.org, GPL).
(cd output && sha256sum "$NAME.iso") > "output/$NAME.iso.sha256"
cp build/live-image-amd64.packages "output/$NAME.packages.txt"
# Marker for tools/release.sh: this repository's simpleos package is the one in this ISO (a later --config-only
# rebuilds output/repo without the marker). Dot file: not uploaded as a release asset.
(cd output/repo && sha256sum simpleos_*_all.deb) > output/repo/.in-iso
# ... and the state of the sources it was built from: dirty if they (BUILT_FROM) were not committed at the start, are
# not now, or changed in a commit made during the build (another HEAD with only docs changed stays clean)
dirty=$START_DIRTY
uncommitted && dirty=1
if [[ $START_COMMIT == unknown ]] || ! git diff --quiet "$START_COMMIT" HEAD -- "${BUILT_FROM[@]}" 2>/dev/null; then dirty=1; fi
# channel=off: hook 98 could not reach the update channel and switched it off in the image (#233) – fine for a test
# ISO, but a live session of a released ISO would never see Simple OS updates; release.sh refuses it
channel=on
grep -q 'Simple OS update channel: .* not reachable – switched off' build/build.log && channel=off
# ... or it is off in the repository (2.0 until #106)
grep -qx 'Enabled: no' config/includes.chroot/etc/apt/sources.list.d/simpleos.sources && channel=off
# test=1: checks may have failed. An older Simple-OS.iso can still be next to this output/repo, so release.sh asks here
# iso=: the checksum of this build's ISO. The ISO and output/repo do not always stay together (the release key can be
# on another computer than the build) – release.sh refuses to publish output/repo with another ISO than this one
printf 'commit=%s\ndirty=%s\nchannel=%s\ntest=%s\niso=%s\n' "$START_COMMIT" "$dirty" "$channel" "$TEST" \
    "$(cut -d' ' -f1 "output/$NAME.iso.sha256")" > output/repo/.build-state

echo "Done: output/$NAME.iso (log: build/build.log)"
echo "  Checksum:     output/$NAME.iso.sha256  ($(cut -d' ' -f1 "output/$NAME.iso.sha256"))"
echo "  Package list: output/$NAME.packages.txt"
if [[ $TEST == 1 ]]; then
    echo "  Test build – not for a release. $(grep -c '^SIMPLEOS VERIFY FAILED: ' build/build.log || true) failed checks:"
    grep '^SIMPLEOS VERIFY FAILED: ' build/build.log | sed 's/^/    /' || true
    exit 0
fi
echo "  Updates:      output/repo (edition package + repository; release: ./tools/release.sh sign && ./tools/release.sh publish)"
