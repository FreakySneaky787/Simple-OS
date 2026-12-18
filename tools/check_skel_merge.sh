#!/usr/bin/env bash
# Simple OS – will the update reach the accounts? (called by tools/build_deb.sh)
#
# At sign-in the edition tool merges a changed /etc/skel file into the account's own copy with diff3 (base = the
# version the copy came from). If Simple OS changed lines right next to lines the account's copy changed, diff3
# gives up and the copy stays OLD ("kept … changed in the same places" in ~/.cache/simpleos-edition.log) – the update
# silently never arrives. 1.0.5 nearly shipped like that (menu.xml: diff3 lined up the removed installer block
# differently on both sides – the edition tool now merges without that block, see merge_file).
# Simulates the copies every installed account has, from the files of the last release tag:
#   menu.xml   without the "Install Simple OS" block (simpleos-post-install), with office entries (office-menu)
#              -> a conflict is an ERROR (every installed system looks like that)
#   any file   with an own line at the end (people add to autostart …) -> a conflict is a WARNING
# "The last release" = the newest tag v<version> that is older than the version being built – of the whole clone, not
# only of this branch: a release that is not merged into this commit (a hotfix made on main, 1.2.2.1) is what installed
# systems have, and it gives a warning (#254; tools/release.sh publish refuses it).
# Release tags are made on GitHub (tools/release.sh publish) and only reach this clone with "git fetch --tags" (#77):
# a gap in the version numbers (v1.0.4 found, 1.0.6 built; v1.2.2 found, 1.2.2.2 built) gives a warning.
# Without a git repository (source tarball): nothing to compare, exit 0. In a repository, no release tag or a git
# error is a failure (#229): the build runs as root on the user's clone, git refused it ("dubious ownership", stderr
# thrown away) and the check said "no release tag – skipped" in every real build – hence safe.directory.
set -uo pipefail
PROJECT=${1:?project folder}
INC=${2:?includes.chroot of the build}
SKEL=etc/skel
command -v git >/dev/null && command -v diff3 >/dev/null || { echo "check_skel_merge: git/diff3 missing – skipped"; exit 0; }
g() { git -c safe.directory='*' -C "$PROJECT" "$@"; }
[ -e "$PROJECT/.git" ] || { echo "check_skel_merge: no git repository (source tarball?) – skipped"; exit 0; }
tags=$(g tag --list 'v*' --sort=-v:refname) || {
    echo "check_skel_merge: git cannot read $PROJECT – the update to existing accounts cannot be checked" >&2; exit 1; }
cur=$(sed -n 's/^VERSION_ID="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' "$INC/usr/lib/os-release" 2>/dev/null)
prev=
while IFS= read -r t; do
    v=${t#v}
    [[ $v =~ ^[0-9]+(\.[0-9]+)*$ ]] || continue
    # older than the version being built (without one: the newest tag)
    if [ -z "$cur" ] || { [ "$v" != "$cur" ] && [ "$(printf '%s\n%s\n' "$v" "$cur" | sort -V | head -n 1)" = "$v" ]; }; then
        prev=$t
        break
    fi
done <<<"$tags"
[ -n "$prev" ] || {
    echo "check_skel_merge: no release tag older than $cur in this clone – run 'git fetch --tags origin' and build again" >&2
    exit 1; }
# A release this commit does not contain (#254): the hotfix's fixes and file versions would be missing in this edition
if ! g merge-base --is-ancestor "$prev" HEAD 2>/dev/null; then
    echo "check_skel_merge: warning – the release $prev is not part of this commit: merge it before releasing" >&2
    echo "  (git merge $prev – e.g. a hotfix made on main); tools/release.sh publish refuses it." >&2
fi
# The release just before $cur: its last version part one lower (1.2.3 -> 1.2.2, 1.2.2.2 -> 1.2.2.1). An older newest
# tag (v1.2.1 for 1.2.3) means a release in between is most likely only missing here. All parts count (#254: only
# X.Y.Z did, so a hotfix 1.2.2.2 built on v1.2.2 never warned). Last part 0 (1.3.0, 2.0): no guess.
last=${cur##*.}
if [ -n "$cur" ] && [[ $last =~ ^[1-9][0-9]*$ ]]; then
    before=${cur%"$last"}$((last - 1))
    if [ "${prev#v}" != "$before" ] && [ "$(printf '%s\n%s\n' "${prev#v}" "$before" | sort -V | head -n 1)" = "${prev#v}" ]; then
        echo "check_skel_merge: warning – the newest release tag here is $prev, but $cur is being built: is a release in between" >&2
        echo "  missing in this clone? Run 'git fetch --tags origin' and build again (the check compares with $prev)." >&2
    fi
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
strip() { sed '/simpleos-installer-begin/,/simpleos-installer-end/d' "$1"; }
errors=0

old() {  # PATH below etc/skel -> file of the last release (1 = did not exist)
    g show "$prev:config/includes.chroot/$SKEL/$1" > "$tmp/old" 2>/dev/null
}
merges() {  # USER BASE NEW -> 0 if diff3 merges without a conflict
    diff3 -m "$1" "$2" "$3" > "$tmp/merged" 2>/dev/null
}

menu=.config/openbox/menu.xml
if old "$menu" && ! cmp -s "$tmp/old" "$INC/$SKEL/$menu"; then
    strip "$tmp/old" > "$tmp/user"
    SIMPLEOS_OFFICE_APPS="writer calc impress onlyoffice" sh "$INC/usr/local/lib/simpleos/office-menu" "$tmp/user"
    strip "$tmp/old" > "$tmp/base-stripped"
    strip "$INC/$SKEL/$menu" > "$tmp/new-stripped"
    # as the edition tool merges it (merge_file): the account's copy has no installer block -> base and new without it
    if ! merges "$tmp/user" "$tmp/base-stripped" "$tmp/new-stripped"; then
        echo "check_skel_merge: ERROR – $menu of $prev does not merge into installed accounts (installer block removed," >&2
        echo "  office entries added). Keep the lines next to the office marker as they were." >&2
        errors=1
    fi
fi

while IFS= read -r f; do
    p=${f#"$INC/$SKEL/"}
    old "$p" || continue
    cmp -s "$tmp/old" "$f" && continue
    { cat "$tmp/old"; echo "# a line of your own"; } > "$tmp/user"
    merges "$tmp/user" "$tmp/old" "$f" ||
        echo "check_skel_merge: warning – $p: an account that added a line at the end keeps the old version (change the end of the file less)"
done < <(find "$INC/$SKEL" -type f ! -name '*.png' ! -name '*.svg')

[ "$errors" -eq 0 ] && echo "check_skel_merge: /etc/skel changes since $prev merge into existing accounts"
exit "$errors"
