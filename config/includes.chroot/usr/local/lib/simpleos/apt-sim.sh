# Simple OS – which updates apt would install (#205): one rule for the root helper (simpleos-system-setup --upgrade)
# and the update window (simpleos-update), so both count the same – and one simulation per check instead of up to six.
# The rule: "full-upgrade" (it also takes updates with new or changed dependencies, e.g. split firmware packages from
# backports – "upgrade --with-new-pkgs" held them back while the window counted them, and after the update the same
# updates were pending again), unless it would remove a package ("Remv"); then "upgrade --with-new-pkgs", which never
# removes. apt-get -s needs no root. POSIX sh, sourced; English apt output (c_run of i18n.sh). Test: APT_GET (the apt-get).
#
# sos_apt_sim   runs the simulation(s) and sets
#   SOS_SIM_FULL, SOS_SIM_FULL_RC   "apt-get -s full-upgrade" and its exit code (not 0: apt cannot even simulate –
#                                   broken dependencies)
#   SOS_SIM_MODE                    full | safe
#   SOS_SIM, SOS_SIM_RC             the simulation of that mode (in mode full the same as SOS_SIM_FULL)
# sos_apt_pending   stdin = a simulation -> names of the packages that get a new version ("Inst name [old] (new …)";
#                   new packages without "[old]", e.g. the kernel behind linux-image-amd64, do not count)
# sos_dpkg_broken   0 = an installation was interrupted, dpkg has to finish it ("Repair the software installation")
# sos_apt_held      after sos_apt_sim: updates only full-upgrade would install – they would remove other packages
sos_apt_sim() {
    SOS_SIM_FULL=$(c_run ${APT_GET:-apt-get} -s full-upgrade 2>/dev/null)
    SOS_SIM_FULL_RC=$?
    if [ "$SOS_SIM_FULL_RC" -eq 0 ] && ! printf '%s\n' "$SOS_SIM_FULL" | grep -q '^Remv '; then
        SOS_SIM_MODE=full SOS_SIM=$SOS_SIM_FULL SOS_SIM_RC=0
        return 0
    fi
    SOS_SIM_MODE=safe
    SOS_SIM=$(c_run ${APT_GET:-apt-get} -s upgrade --with-new-pkgs 2>/dev/null)
    SOS_SIM_RC=$?
    return 0
}
# A package that is not completely installed (power cut or a failed installation): apt's simulation says nothing about
# it, so the window said "up to date" and never offered the repair. A removed package's settings (config-files) are fine.
sos_dpkg_broken() {
    pgrep -u 0 -x 'apt-get|apt|dpkg' >/dev/null 2>&1 && return 1   # one is being installed right now
    dpkg-query -W -f='${db:Status-Status}\n' 2>/dev/null |
        grep -qx -e half-installed -e unpacked -e half-configured -e triggers-awaited -e triggers-pending
}
sos_apt_pending() { awk '$1 == "Inst" && $3 ~ /^\[/ { print $2 }'; }
sos_apt_held() {
    [ "${SOS_SIM_MODE:-}" = safe ] && [ "${SOS_SIM_FULL_RC:-1}" -eq 0 ] || return 0
    { printf '%s\n' "$SOS_SIM" | sos_apt_pending | sed 's/^/S /'
      printf '%s\n' "$SOS_SIM_FULL" | sos_apt_pending | sed 's/^/F /'; } |
        awk '$1 == "S" { s[$2] = 1; next } !($2 in s) { print $2 }'
}
# Firmware too (#262): "fwupdmgr get-updates --json" on stdin -> one line per device with an update (its name; in the
# JSON the device name comes before "Releases", release names only after it). The update window lists them, the
# helper only asks whether there is one – they parsed it two ways.
sos_fw_devices() {
    awk '/"Name" *:/ { n = $0; sub(/^[^:]*: *"/, "", n); sub(/",? *$/, "", n) }
         /"Releases" *: *\[/ { if (n != "") print n; n = "" }'
}
