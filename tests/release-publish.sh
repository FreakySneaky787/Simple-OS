#!/usr/bin/env bash
# Simple OS – test of the release tools: ./tools/release.sh publish only takes the ISO that was built together with
# output/repo, and only with a boot test of its own; never a test build, and never with the update channel switched off.
#   ./tests/release-publish.sh
#
# The build_iso.sh and release.sh of this folder run in a throwaway copy: with a stand-in for the container (it leaves
# what a build leaves, in no time), a signing key made for the test, a folder as "GitHub" and a stand-in for gh that
# knows no release and refuses to create one. Nothing is built, nothing is signed with the release key, nothing is
# uploaded. A case is judged by where publish stops: at creating the draft (every check before it passed) or earlier.
# Exit 0 = all cases passed. Needs git, gpg, gzip and python3 (publish checks the translations).
set -euo pipefail
src=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
export SIMPLEOS_GNUPGHOME=$tmp/gnupg GH_CALLS=$tmp/gh-calls
trap 'GNUPGHOME=$SIMPLEOS_GNUPGHOME gpgconf --kill gpg-agent 2>/dev/null || true; rm -rf "$tmp"' EXIT
rc=0
ok() { echo "ok: $*"; }
failed() { echo "FAILED: $*" >&2; sed 's/^/    /' "$tmp/out" >&2; rc=1; }

# --- A copy of the tree (tracked and new files) that could be released: no notice of the branch next in the README,
# release notes about this version, the update channel on (the branch of a new Debian base has it switched off until
# it has a channel of its own, #106), the test's key as the release key – committed, and pushed to its "GitHub"
work=$tmp/work
mkdir "$work" "$tmp/bin" "$SIMPLEOS_GNUPGHOME"
chmod 700 "$SIMPLEOS_GNUPGHOME"
(cd "$src" && git ls-files -co --exclude-standard -z | tar -c --null -T -) | tar -x -C "$work"
cd "$work"
. tools/lib.sh   # osr_value
osr=config/includes.chroot/usr/lib/os-release
T_VERSION=$(osr_value VERSION_ID "$osr") T_SUITE=$(osr_value VERSION_CODENAME "$osr")
export T_VERSION T_SUITE
sed -i '/simpleos-next-branch/d' README.md
sed -i "1s/.*/# Simple OS $T_VERSION/" RELEASE_NOTES.md
sed -i '/^Enabled: no$/d' config/includes.chroot/etc/apt/sources.list.d/simpleos.sources
GNUPGHOME=$SIMPLEOS_GNUPGHOME gpg --batch --quiet --pinentry-mode loopback --passphrase '' \
    --quick-generate-key "Simple OS test key" ed25519 sign never
GNUPGHOME=$SIMPLEOS_GNUPGHOME gpg --armor --export > config/includes.chroot/usr/share/keyrings/simpleos-archive-keyring.asc
git init -q -b main
git add -A
git -c user.name=test -c user.email=test@invalid -c commit.gpgsign=false commit -q -m "the tree under test"
git init -q --bare "$tmp/github.git"
git remote add origin "$tmp/github.git"
git push -q origin main

# --- Stand-ins. The container: "build" (the image) does nothing; "run" leaves in build/ and output/repo what the
# container's build leaves there. $T_BUILD tells one build from the next
cat > "$tmp/bin/container" <<'EOF'
#!/bin/sh
[ "$1" = run ] || exit 0
lists=build/chroot/var/lib/apt/lists
mkdir -p "$lists"
: > "$lists/deb.debian.org_debian_dists_${T_SUITE}_main_binary-amd64_Packages"
: > "$lists/security.debian.org_dists_${T_SUITE}-security_main_binary-amd64_Packages"
echo 'Simple OS verify: OK' > build/build.log
echo "the ISO of build $T_BUILD" > build/live-image-amd64.hybrid.iso
printf 'simpleos\t%s+2026010100000%s\n' "$T_VERSION" "$T_BUILD" > build/live-image-amd64.packages
rm -rf output/repo
mkdir -p output/repo
cd output/repo
echo "the package of build $T_BUILD" > "simpleos_${T_VERSION}_all.deb"
printf 'Package: simpleos\nVersion: %s+2026010100000%s\n' "$T_VERSION" "$T_BUILD" > Packages
gzip -k Packages
echo "Origin: Simple OS, build $T_BUILD" > Release
EOF
# gh: a public repository without a release; creating one fails, so publish ends there
cat > "$tmp/bin/gh" <<'EOF'
#!/bin/sh
echo "$1 $2" >> "$GH_CALLS"
case "$1 $2" in
    "repo view") echo PUBLIC ;;
    "release view") echo "release not found" >&2; exit 1 ;;
    *) exit 1 ;;
esac
EOF
chmod +x "$tmp/bin/container" "$tmp/bin/gh"

# build N: the ISO and output/repo as ./build_iso.sh leaves them, then the boot test's record of this ISO (the lines of
# output/.qemu-test that publish reads, both modes passed) and the signature
build() {
    T_BUILD=$1 CONTAINER_CMD=$tmp/bin/${CONTAINER:-container} ./build_iso.sh > "$tmp/out" 2>&1 ||
        { failed "build_iso.sh did not run through"; exit 1; }
    printf 'iso=%s\ncommit=%s\nbios=pass\nuefi=pass\n' "$(sha256sum output/Simple-OS.iso | cut -d' ' -f1)" \
        "$(git rev-parse HEAD)" > output/.qemu-test
    ./tools/release.sh sign > "$tmp/out" 2>&1 || { failed "release.sh sign did not run through"; exit 1; }
}
# publish, and whether it asked GitHub for the draft: then every check before the upload passed
publish() { : > "$GH_CALLS"; PATH=$tmp/bin:$PATH ./tools/release.sh publish > "$tmp/out" 2>&1 || true; }
drafted() { grep -qx 'release create' "$GH_CALLS"; }

# --- 1. The ISO of the same build: publish gets as far as creating the draft
build 1
cp -a output "$tmp/build1"
build 2
publish
if drafted; then ok "the ISO that was built together with output/repo is accepted"
else failed "publish refused the ISO of its own build"; fi

# --- 2. The same ISO, but the boot test's record is of another one: refused
cp -a "$tmp/build1/.qemu-test" output/
publish
if drafted; then failed "publish took an ISO that was not boot-tested (the record is of another ISO)"
elif ! grep -q 'the boot test was made with another ISO' "$tmp/out"; then
    failed "publish stopped, but not because of the boot test"
else ok "an ISO without a boot test of its own is refused"; fi

# --- 3. The ISO of another build next to this output/repo, with its checksum, its package list and its passed boot
# test: how output/ looks on the computer with the release key when only output/repo of the new build was copied there
# (at the release of 1.2.4 the ISO of 1.2.3 still lay in output/). Refused, and for this reason
cp -a "$tmp/build1"/Simple-OS.* output/
publish
if drafted; then failed "publish would have uploaded the ISO of another build"
elif ! grep -q 'is not the ISO of the build that made output/repo' "$tmp/out"; then
    failed "publish stopped, but not because of the ISO"
else ok "the ISO of another build is refused"; fi

# refused NAME TEXT: publish stopped before the draft, and for this reason
refused() {
    if drafted; then failed "publish would have gone on: $1"
    elif ! grep -q "$2" "$tmp/out"; then failed "publish stopped, but not because of: $1"
    else ok "$1 is refused"; fi
}
# --- 4. output/repo of a test build (./build_iso.sh --test: checks may have failed), with the ISO of a normal build still
# in output/ under its own name
sed 's/Simple OS verify: OK/Simple OS verify: finished (test build)/' "$tmp/bin/container" > "$tmp/bin/container-test"
chmod +x "$tmp/bin/container-test"
build 3
cp output/Simple-OS.iso "$tmp/build3.iso"
T_BUILD=4 CONTAINER_CMD=$tmp/bin/container-test ./build_iso.sh --test > "$tmp/out" 2>&1 || failed "build_iso.sh --test did not run through"
cmp -s output/Simple-OS.iso "$tmp/build3.iso" || failed "a test build replaced Simple-OS.iso"
publish
refused "a test build" 'is from a test build'

# --- 5. GitHub was not reachable during the build: hook 98 switched the update channel off in the image (#233)
sed "/Simple OS verify: OK/a echo 'Simple OS update channel: x not reachable – switched off in the image' >> build/build.log" \
    "$tmp/bin/container" > "$tmp/bin/container-off"
chmod +x "$tmp/bin/container-off"
CONTAINER=container-off build 5
publish
refused "an ISO with the update channel switched off by the build" 'update channel was not reachable'

# --- 6. The update channel is off in the tree: 2.x has none of its own yet, and "latest" is the channel of every 1.x system
# (Debian 12) – published now, 2.0 would be offered to them as a normal update (#106)
echo 'Enabled: no' >> config/includes.chroot/etc/apt/sources.list.d/simpleos.sources
git -c user.name=test -c user.email=test@invalid -c commit.gpgsign=false commit -q -a -m "channel off"
git push -q origin main
build 6
publish
refused "a release while the update channel is off in the tree (#106)" 'update channel is switched off in'

[ "$rc" = 0 ] && echo "release-publish: all passed" || echo "release-publish: FAILED – see above" >&2
exit "$rc"
