#!/usr/bin/env bash
# Simple OS – release a new edition: sign the update repository and publish it on GitHub.
#   ./tools/release.sh key        once: create the release signing key (asks for a passphrase) and put the public key
#                                 into the image (config/includes.chroot/usr/share/keyrings/simpleos-archive-keyring.asc)
#   ./tools/release.sh version X.Y.Z
#                                 set the version of the next edition everywhere it is shown: VERSION_ID (what the build
#                                 and the package use), VERSION and PRETTY_NAME in usr/lib/os-release, the installer's
#                                 branding (etc/calamares/branding/simpleos/branding.desc). The build refuses a mismatch.
#                                 The package simpleos gets X.Y.Z+<build time> (tools/build_deb.sh, #102).
#   ./tools/release.sh sign       sign output/repo (after ./build_iso.sh): InRelease + Release.gpg
#   ./tools/release.sh publish [--no-iso]
#                                 GitHub release v<VERSION> with the ISO and the signed repository, then mark it as
#                                 "latest" – from that moment every installed Simple OS is offered the new edition.
#                                 Every release carries an ISO (#114): README and website send new users to the
#                                 latest release for the ISO. --no-iso is refused unless SIMPLEOS_ALLOW_NO_ISO=1 – and
#                                 then README, website and the release text must point to the last ISO yourself.
#
# Installed systems read the repository from https://github.com/<owner>/<repo>/releases/latest/download/
# (/etc/apt/sources.list.d/simpleos.sources). So EVERY release must carry the repository files – a "latest" release
# without them breaks "Check for updates" on all systems. publish therefore creates a draft first, uploads everything,
# checks the asset list and only then publishes it.
# New edition: ./tools/release.sh version X.Y.Z, commit and push, ./build_iso.sh, test (TESTING.md),
# ./tools/release.sh sign && ./tools/release.sh publish.
# The private key lives outside the repository ($SIMPLEOS_GNUPGHOME, default ~/.local/share/simpleos-release/gnupg).
# Back it up: without it no further update can be signed, and installed systems only trust this key.
set -euo pipefail
cd "$(dirname "$0")/.."
. tools/lib.sh   # BUILT_FROM, osr_value, valid_version, version_newer

GNUPGHOME=${SIMPLEOS_GNUPGHOME:-$HOME/.local/share/simpleos-release/gnupg}
export GNUPGHOME
# pinentry in the terminal (passphrase of the key)
GPG_TTY=$(tty 2>/dev/null || true)
export GPG_TTY
PUBKEY=config/includes.chroot/usr/share/keyrings/simpleos-archive-keyring.asc
OSR=config/includes.chroot/usr/lib/os-release
BRANDING=config/includes.chroot/etc/calamares/branding/simpleos/branding.desc
SOURCES=config/includes.chroot/etc/apt/sources.list.d/simpleos.sources
REPO=output/repo
ISO=output/Simple-OS.iso
REPO_FILES=(Packages Packages.gz Release InRelease Release.gpg)

die() { echo "release: $*" >&2; exit 1; }
version() { osr_value VERSION_ID "$OSR"; }
# owner/repo from the APT source (the URL installed systems really use)
gh_repo() { sed -n 's|^URIs: *https://github.com/\([^/]*/[^/]*\)/releases/latest/download/$|\1|p' "$SOURCES"; }

cmd_key() {
    [ -e "$PUBKEY" ] && die "$PUBKEY exists already – installed systems trust that key. Delete it only if you really want a new one."
    command -v gpg >/dev/null || die "gpg missing"
    mkdir -p "$GNUPGHOME"
    chmod 0700 "$GNUPGHOME"
    if ! gpg --list-secret-keys 2>/dev/null | grep -q .; then
        echo "Creating the Simple OS release key (choose a passphrase – you need it for every release) …"
        gpg --quick-generate-key "Simple OS Release Signing Key" ed25519 sign never
    fi
    mkdir -p "${PUBKEY%/*}"
    gpg --armor --export > "$PUBKEY"
    grep -q 'BEGIN PGP PUBLIC KEY BLOCK' "$PUBKEY" || { rm -f "$PUBKEY"; die "export failed"; }
    echo "Public key: $PUBKEY (commit it)"
    echo "Private key: $GNUPGHOME – BACK IT UP (e.g. gpg --export-secret-keys --armor > a safe place)."
}

# The repository is signed with the key the image trusts (not just any key in the keyring)
check_signature() {
    local tmp
    tmp=$(mktemp -d)
    GNUPGHOME=$tmp gpg --quiet --import "$PUBKEY" 2>/dev/null
    GNUPGHOME=$tmp gpg --quiet --verify "$REPO/InRelease" 2>/dev/null &&
        GNUPGHOME=$tmp gpg --quiet --verify "$REPO/Release.gpg" "$REPO/Release" 2>/dev/null
    local rc=$?
    rm -rf "$tmp"
    return $rc
}

check_repo() {
    local v
    v=$(version)
    for f in "${REPO_FILES[@]}"; do [ -s "$REPO/$f" ] || die "$REPO/$f missing – ./build_iso.sh, then ./tools/release.sh sign"; done
    [ -f "$REPO/simpleos_${v}_all.deb" ] || die "$REPO/simpleos_${v}_all.deb missing – the repository is from another version (os-release says $v)"
    # "X.Y.Z+<build time>" (tools/build_deb.sh, #102); plain "X.Y.Z" up to 1.0.7
    awk -v v="$v" '/^Package: simpleos$/ { p = 1 } p && /^Version:/ { if ($2 == v || $2 ~ ("^" v "\\+[0-9]+$")) found = 1; p = 0 } END { exit !found }' "$REPO/Packages" ||
        die "Packages does not list simpleos $v"
    check_signature || die "the signature does not match $PUBKEY"
    # GitHub renames asset names with other characters (+ ~ : …) – apt would then not find the file
    local f
    for f in "$REPO"/*; do
        [[ ${f##*/} =~ ^[A-Za-z0-9._-]+$ ]] || die "file name ${f##*/} is not allowed as a GitHub asset"
    done
}

cmd_version() {
    local v=${1:-} cur
    valid_version "$v" || die "usage: ./tools/release.sh version X.Y.Z (digits and dots, e.g. 1.0.1)"
    cur=$(version)
    if [ -n "$cur" ] && version_newer "$cur" "$v"; then
        die "$v is older than the current version $cur – installed systems never go back to an older edition"
    fi
    sed -i -e "s/^VERSION_ID=.*/VERSION_ID=\"$v\"/" -e "s/^VERSION=.*/VERSION=\"$v\"/" \
        -e "s/^PRETTY_NAME=.*/PRETTY_NAME=\"Simple OS v$v\"/" "$OSR"
    sed -i -E -e "s/^( *(version|shortVersion): *).*/\1\"$v\"/" \
        -e "s/^( *(versionedName|shortVersionedName): *).*/\1\"Simple OS $v\"/" "$BRANDING"
    [ "$(version)" = "$v" ] && [ "$(grep -cE "^ *(version|shortVersion): *\"$v\"\$|^ *(versionedName|shortVersionedName): *\"Simple OS $v\"\$" "$BRANDING")" = 4 ] ||
        die "could not set the version in $OSR / $BRANDING – check both files"
    echo "Version $v set in $OSR and $BRANDING."
    local notes=config/includes.chroot/usr/share/simpleos/whats-new
    [ "$(head -n1 "$notes" 2>/dev/null)" = "# Simple OS $v" ] ||
        echo "Also write the highlights of $v into $notes (first line '# Simple OS $v') – the build checks it."
    echo "Next: commit and push, ./build_iso.sh, test (TESTING.md), ./tools/release.sh sign, ./tools/release.sh publish"
}

cmd_sign() {
    [ -s "$REPO/Release" ] || die "$REPO/Release missing – build first (./build_iso.sh)"
    [ -s "$PUBKEY" ] || die "no release key – ./tools/release.sh key"
    # Never sign as root: the key is in this user's keyring. A build started as root (sudo ./build_iso.sh) left
    # output/ to root up to 1.0.5 (#71) – gpg then failed with "can't create 'output/repo/InRelease': Permission denied"
    [ "$(id -u)" -ne 0 ] || [ -n "${SIMPLEOS_GNUPGHOME:-}" ] || die "run sign as your user, not with sudo (the release key is in your keyring)"
    if [ ! -w "$REPO" ]; then
        local owner
        owner=$(stat -c %U "$REPO")
        [ "$owner" != "$(id -un)" ] || die "$REPO is not writable – chmod u+w $REPO"
        die "$REPO belongs to $owner – give it back once: sudo chown -R $(id -un): output"
    fi
    rm -f "$REPO/InRelease" "$REPO/Release.gpg"
    # The passphrase comes from pinentry (no --batch – it would not ask)
    gpg --yes --digest-algo SHA512 --clearsign -o "$REPO/InRelease" "$REPO/Release"
    gpg --yes --digest-algo SHA512 --armor --detach-sign -o "$REPO/Release.gpg" "$REPO/Release"
    check_repo
    echo "Signed: $REPO (Simple OS $(version))"
}

# The files of a draft: name<TAB>size<TAB>sha256:…, only completely uploaded ones
draft_assets() { gh release view "$1" -R "$2" --json assets -q '.assets[] | select(.state == "uploaded") | "\(.name)\t\(.size)\t\(.digest)"'; }
# has_asset FILE LIST: this very file is in the draft
has_asset() {
    local sum
    sum=$(sha256sum "$1" | cut -d' ' -f1)
    grep -qxF "$(printf '%s\t%s\tsha256:%s' "${1##*/}" "$(stat -c %s "$1")" "$sum")" <<<"$2"
}

cmd_publish() {
    local with_iso=1
    [ "${1:-}" = --no-iso ] && with_iso=0
    # A release without an ISO becomes "latest" without one: README ("Download … from the latest release") and the
    # website's download checklist then lead nowhere (#114). Only on purpose, with the links fixed by hand.
    if [ "$with_iso" = 0 ] && [ "${SIMPLEOS_ALLOW_NO_ISO:-}" != 1 ]; then
        die "--no-iso: the new release would be \"latest\" without an ISO – README and website send new users there (#114).
     Build an ISO (sudo ./build_iso.sh) and publish without --no-iso. Only for an emergency hotfix:
     SIMPLEOS_ALLOW_NO_ISO=1 ./tools/release.sh publish --no-iso, then point README, website and the release text
     to the ISO of the last release that has one."
    fi
    # A test build (./build_iso.sh --test) may have failed checks. Asked first and also for --no-iso: with an older
    # Simple-OS.iso still in output/ nothing below would notice
    case "$(sed -n 's/^test=//p' "$REPO/.build-state" 2>/dev/null)" in
        0) ;;
        1) die "output/repo is from a test build (./build_iso.sh --test) – run ./build_iso.sh, then sign and publish" ;;
        *) die "output/repo/.build-state does not say how it was built – run ./build_iso.sh again, then sign and publish" ;;
    esac
    # Every release becomes "latest", the channel of every 1.x system (Debian 12). While the source is switched off in the
    # tree, 2.x has no channel of its own yet: published now, 2.0 would be offered to 1.x as a normal update (#106)
    ! grep -qx 'Enabled: no' "$SOURCES" ||
        die "the update channel is switched off in $SOURCES – 1.x and 2.x need one each before 2.0 is published (#106)"
    command -v gh >/dev/null || die "GitHub CLI (gh) missing"
    local v repo tag latest
    v=$(version)
    repo=$(gh_repo)
    [ -n "$repo" ] || die "no GitHub URL in $SOURCES"
    tag="v$v"
    check_repo
    # The release text is RELEASE_NOTES.md, so it must be about this version. And a feature release comes from the branch
    # next: its notice at the top of the README ("still being tested") must be gone first (docs/MAINTAINING.md, section 7)
    # (both as committed: the release's source code has the files of HEAD, not of this folder – #274)
    git diff --quiet HEAD -- RELEASE_NOTES.md README.md || die "RELEASE_NOTES.md or README.md has uncommitted changes – commit and push them first"
    [ "$(head -n1 RELEASE_NOTES.md 2>/dev/null)" = "# Simple OS $v" ] ||
        die "RELEASE_NOTES.md is not about $v (first line must be '# Simple OS $v') – write the release text first"
    # Every text of the tools translated (#43) – otherwise a German system shows English bits of this release
    python3 tools/i18n.py check >/dev/null 2>&1 || die "translations incomplete – run ./tools/i18n.py check (and extract)"
    ! grep -q 'simpleos-next-branch' README.md ||
        die "README.md still has the notice of the branch next at the top – remove it, commit, push, then publish"
    # The next edition recognizes unchanged files by their versions in git – an edition from uncommitted files
    # would not be in it (its files would count as "changed by the user" forever)
    [ -z "$(git status --porcelain -- "${BUILT_FROM[@]}")" ] || die "uncommitted changes in config/, tools/, po/, tests/, Containerfile or build_iso.sh – commit, rebuild, then publish"
    # The tag must point to the commit that was built: without --target, "gh release create" tags the newest commit of
    # GitHub's default branch – another one as soon as something is not pushed yet (the release's source code would
    # then not be the ISO's). So: this commit, and it must be on GitHub already.
    local head tagged
    head=$(git rev-parse HEAD)
    git fetch --quiet --tags origin || die "git fetch origin failed (network? a local tag that differs from GitHub's?)"
    [ -n "$(git branch -r --contains "$head")" ] || die "commit ${head:0:7} is not on GitHub yet – git push first, then publish"
    # Releases come from main (docs/MAINTAINING.md, section 7): README and website link to files there, and the next
    # hotfix starts there (#274)
    git merge-base --is-ancestor "$head" origin/main || die "commit ${head:0:7} is not on main – merge it (git switch main && git merge next), push, then publish"
    tagged=$(git rev-parse -q --verify "refs/tags/$tag^{commit}" || true)
    [ -z "$tagged" ] || [ "$tagged" = "$head" ] || die "tag $tag exists already and points to ${tagged:0:7}, not to ${head:0:7}"
    # The ISO and the update package must come from this commit: build_iso.sh records the commit and whether config/ and
    # tools/ were clean (output/repo/.build-state). A commit made after the build would be in the release's source code
    # but not in what installed systems download.
    local bcommit bdirty
    bcommit=$(sed -n 's/^commit=//p' "$REPO/.build-state" 2>/dev/null)
    bdirty=$(sed -n 's/^dirty=//p' "$REPO/.build-state" 2>/dev/null)
    [ -n "$bcommit" ] || die "output/repo/.build-state missing – run ./build_iso.sh again (it records the commit the build is made from)"
    [ "$bdirty" = 0 ] || die "the build was made from uncommitted changes in config/, tools/, po/, tests/, Containerfile or build_iso.sh – commit, run ./build_iso.sh again, then sign and publish"
    git cat-file -e "$bcommit^{commit}" 2>/dev/null || die "the build commit ${bcommit:0:7} is unknown here – run ./build_iso.sh again"
    git diff --quiet "$bcommit" "$head" -- "${BUILT_FROM[@]}" ||
        die "config/, tools/, po/, Containerfile or build_iso.sh changed since the build (${bcommit:0:7} → ${head:0:7}): the ISO and the update package do not contain it – run ./build_iso.sh again, then sign and publish"
    local assets=()
    for f in "$REPO"/*; do assets+=("$f"); done
    if [ "$with_iso" = 1 ]; then
        [ -f "$ISO" ] || die "$ISO missing (or --no-iso for an update without a new ISO)"
        # GitHub takes release files up to 2 GiB (the zstd squashfs since 1.1, #19, made the ISO ~6 % bigger)
        [ "$(stat -c %s "$ISO")" -lt 2147483648 ] || die "$ISO is 2 GiB or bigger – GitHub does not accept it as a release file"
        # Same build: the ISO must contain this repository's simpleos package (a later --config-only rebuilds output/repo
        # without the marker build_iso.sh writes; file times do not help – live-build dates the ISO to the build start)
        (cd "$REPO" && sha256sum --quiet -c .in-iso >/dev/null 2>&1) ||
            die "output/repo is not from the ISO build – run ./build_iso.sh again, then sign and publish"
        # … and this ISO must be the one of that build. output/repo can come from another computer than the ISO (the
        # build on one, the release key on the other): the ISO of the release before then still lies in output/, with
        # a boot test that passed, and nothing below would notice (found at the release of 1.2.4). build_iso.sh
        # records the checksum of its ISO next to the package.
        local isosum
        isosum=$(sha256sum "$ISO" | cut -d' ' -f1)
        [ "$(sed -n 's/^iso=//p' "$REPO/.build-state")" = "$isosum" ] ||
            die "$ISO is not the ISO of the build that made output/repo (an older ISO still in output/?) – put that build's ISO there, with its .sha256, its package list and its boot test (output/.qemu-test), or run ./build_iso.sh again, then sign and publish"
        # Hook 98 switched the update channel off because GitHub was not reachable during the build (#233)
        [ "$(sed -n 's/^channel=//p' "$REPO/.build-state")" != off ] ||
            die "the ISO was built while the update channel was not reachable (hook 98 switched it off in the image) – build again with internet"
        # The automatic boot test (tools/qemu-test.sh, #124) must have passed with exactly this ISO, BIOS and UEFI
        local qt=output/.qemu-test
        [ -f "$qt" ] || die "no boot test of this ISO – run ./tools/qemu-test.sh first"
        [ "$(sed -n 's/^iso=//p' "$qt")" = "$isosum" ] ||
            die "the boot test was made with another ISO – run ./tools/qemu-test.sh again"
        grep -qx 'bios=pass' "$qt" && grep -qx 'uefi=pass' "$qt" ||
            die "the boot test did not pass in both modes ($(grep -E '^(bios|uefi)=' "$qt" | tr '\n' ' ')) – see output/qemu-test/"
        assets+=("$ISO" "$ISO.sha256" output/Simple-OS.packages.txt)
    fi
    # Installed systems download without a GitHub login: release files of a private repository are not reachable
    local vis
    vis=$(gh repo view "$repo" --json visibility -q .visibility 2>/dev/null || true)
    [ "$vis" = PUBLIC ] || die "github.com/$repo is ${vis:-not reachable} – make it public first (Settings → Danger Zone → Change visibility); installed systems cannot download updates from a private repository"
    # A draft of this version is what an interrupted publish left behind (#274): go on with it. Published: never again
    local draft
    draft=$(gh release view "$tag" -R "$repo" --json isDraft,targetCommitish -q '"\(.isDraft) \(.targetCommitish)"' 2>/dev/null || true)
    case "$draft" in
        "") ;;
        "true $head") echo "The draft $tag of an interrupted publish is there – going on with it." ;;
        true*) die "there is a draft $tag of another commit (${draft#true }) – look at it on GitHub and delete it (gh release delete $tag -R $repo), then publish again" ;;
        *) die "release $tag exists already – raise the version (./tools/release.sh version X.Y.Z)" ;;
    esac
    # Never go backwards: apt would not install an older edition anyway
    # an API hiccup must not skip both checks below without a word (#265): only "no release yet" counts as none
    local lerr
    if lerr=$(gh release view -R "$repo" --json tagName -q .tagName 2>&1); then
        latest=$lerr
    else
        case "$lerr" in
            *"release not found"*|*"no releases"*|*"Not Found"*) latest= ;;
            *) die "the latest release of $repo could not be read: ${lerr:-gh failed}" ;;
        esac
    fi
    latest=${latest#v}
    if [ -n "$latest" ]; then
        if ! version_newer "$v" "$latest"; then
            die "version $v is not newer than the latest release $latest"
        fi
        # The latest release must be part of this commit (#254): a hotfix made on main (1.2.2.1) and not merged into
        # next would be missing in a higher edition without any other check noticing – its fixes gone again, and its
        # file versions unknown to the edition tool (they would count as "changed by the user" on systems that have it)
        git rev-parse -q --verify "refs/tags/v$latest^{commit}" >/dev/null ||
            die "the tag v$latest of the latest release is missing here – git fetch --tags origin, then publish again"
        git merge-base --is-ancestor "v$latest" "$head" ||
            die "the latest release v$latest is not part of commit ${head:0:7} – merge it first (git merge v$latest), build again, then publish"
    fi
    local again="run ./tools/release.sh publish again, it goes on with the draft"
    if [ -z "$draft" ]; then
        echo "Creating draft release $tag on $repo (commit ${head:0:7}) …"
        gh release create "$tag" -R "$repo" --target "$head" --draft --title "Simple OS $v" --notes-file RELEASE_NOTES.md ||
            die "the draft $tag could not be created – $again"
    else
        gh release edit "$tag" -R "$repo" --title "Simple OS $v" --notes-file RELEASE_NOTES.md >/dev/null || die "the draft's text could not be set – $again"
    fi
    # Upload what the draft does not have yet, then every file must be there complete: name, size, SHA-256
    local have missing=()
    have=$(draft_assets "$tag" "$repo") || die "the draft $tag could not be read – NOT published; $again"
    for f in "${assets[@]}"; do has_asset "$f" "$have" || missing+=("$f"); done
    if [ "${#missing[@]}" -gt 0 ]; then
        echo "Uploading ${#missing[@]} of ${#assets[@]} files …"
        gh release upload "$tag" -R "$repo" --clobber "${missing[@]}" || die "upload failed – NOT published; $again"
        have=$(draft_assets "$tag" "$repo") || die "the draft $tag could not be read – NOT published; $again"
    fi
    for f in "${assets[@]}"; do
        has_asset "$f" "$have" || die "${f##*/} is missing or incomplete in the draft $tag – NOT published; $again"
    done
    for f in "${REPO_FILES[@]}" "simpleos_${v}_all.deb"; do
        cut -f1 <<<"$have" | grep -qxF "$f" || die "asset $f missing in the draft $tag – NOT published; is output/repo complete? Then $again"
    done
    gh release edit "$tag" -R "$repo" --draft=false --latest || die "all files are uploaded, but the draft $tag could not be published – $again"
    # The tag was made on GitHub: fetch it, or the next build's check_skel_merge compares with the release before (#77)
    git fetch --quiet --tags origin ||
        echo "release: warning – could not fetch tag $tag from GitHub; run 'git fetch --tags origin' before the next build" >&2
    # As an installed system sees it: anonymous, through "latest"
    curl -fsSL -o /dev/null "https://github.com/$repo/releases/latest/download/InRelease" ||
        die "published, but https://github.com/$repo/releases/latest/download/InRelease cannot be downloaded – check the release on GitHub"
    echo "Published: Simple OS $v – installed systems are offered it at their next update check."
}

case "${1:-}" in
    key)     cmd_key ;;
    version) shift; cmd_version "$@" ;;
    sign)    cmd_sign ;;
    publish) shift; cmd_publish "$@" ;;
    *) sed -n '2,12p' "$0" >&2; exit 2 ;;
esac
