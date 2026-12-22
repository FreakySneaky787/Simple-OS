# shellcheck shell=bash
# Simple OS – what build_iso.sh and the scripts in tools/ share (#223). Sourced: . "$(dirname "$0")/lib.sh"

# What the ISO and the update package are made from (paths in the repository). tests/: the checks a build must pass – an
# ISO built with weakened ones counted as clean (#273); po/: the translations are compiled in (#229)
# shellcheck disable=SC2034
BUILT_FROM=(config tools po tests Containerfile build_iso.sh)

# osr_value KEY FILE: one value of an os-release file, without quotes. VERSION_ID is the version of Simple OS
osr_value() { sed -n "s/^$1=\"\{0,1\}\([^\"]*\)\"\{0,1\}\$/\1/p" "$2"; }

# valid_version V: digits and dots
valid_version() { [[ $1 =~ ^[0-9]+(\.[0-9]+)*$ ]]; }

# version_newer A B: A is newer than B (equal: no)
version_newer() { [ "$1" != "$2" ] && [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -n 1)" = "$1" ]; }

# The menu's "Install Simple OS" block, for sed -f: one definition for the image's tools and the build
# shellcheck disable=SC2034
NO_INSTALLER_SED=usr/local/lib/simpleos/no-installer-entry.sed   # below includes.chroot

# join_verify_hook DIR OUT: the parts of the verify hook, DIR/NN-topic.sh (#222), as the one hook live-build runs last.
# SIMPLEOS_VERIFY=report (./build_iso.sh --test): it lists what failed and lets the build go on – also past a command that
# fails outside check(), like tools/verify-local.sh. Written into the file: hooks get no environment from the build
join_verify_hook() {
    cat "$1"/[0-9][0-9]-*.sh > "$2"
    [ "${SIMPLEOS_VERIFY:-}" != report ] || sed -i -e '1a verify_report=1' -e 's/^set -e$/set +e/' "$2"
    chmod 0755 "$2"
}
