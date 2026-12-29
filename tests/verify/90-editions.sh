# ==== New Simple OS editions: package simpleos (tools/build_deb.sh), update channel, edition tool ====
OSV=$(sed -n 's/^VERSION_ID="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' /usr/lib/os-release)
ED=/usr/share/simpleos/edition
SOSSRC=/etc/apt/sources.list.d/simpleos.sources
# Package version = VERSION_ID + build time (#102): a test build's system is offered the published build of the same version
check "edition: package simpleos not installed as version $OSV+<build time> (os-release VERSION_ID)" \
      "dpkg-query -W -f='\${Status} \${Version}\n' simpleos 2>/dev/null | grep -qxE 'install ok installed $OSV\\+[0-9]{14}'"
# The version everywhere it is shown (./tools/release.sh version X.Y.Z): os-release and the installer (Calamares)
check "version: os-release (VERSION/PRETTY_NAME) or the installer's branding shows another version than $OSV" \
      "grep -qx 'VERSION=\"$OSV\"' /usr/lib/os-release && grep -qx 'PRETTY_NAME=\"Simple OS v$OSV\"' /usr/lib/os-release &&
       [ \"\$(grep -cxE ' *(version|shortVersion): *\"$OSV\"| *(versionedName|shortVersionedName): *\"Simple OS $OSV\"' /etc/calamares/branding/simpleos/branding.desc)\" = 4 ]"
# The image must be exactly the package (includes.chroot is copied over it) – except the live menu with
# "Install Simple OS" and the update channel switched off by hook 98
check "edition: files in the image differ from the package simpleos" \
      "[ -z \"\$(dpkg --verify simpleos 2>&1 | grep -v -e ' /etc/skel/.config/openbox/menu.xml\$' -e ' $SOSSRC\$')\" ]"
check "edition: update source not the signed GitHub release 'latest'" \
      "grep -qE '^URIs: https://github\\.com/[^/]+/[^/]+/releases/latest/download/\$' $SOSSRC && grep -qx 'Suites: ./' $SOSSRC &&
       grep -qx 'Signed-By: /usr/share/keyrings/simpleos-archive-keyring.asc' $SOSSRC &&
       grep -q 'BEGIN PGP PUBLIC KEY BLOCK' /usr/share/keyrings/simpleos-archive-keyring.asc"
check "edition: update source and HOME_URL (os-release) name different GitHub projects" \
      "[ \"\$(sed -n 's|^URIs: https://github.com/\\([^/]*/[^/]*\\)/.*|\\1|p' $SOSSRC | tr A-Z a-z)\" = \"\$(sed -n 's|^HOME_URL=\"https://github.com/\\([^/\"]*/[^/\"]*\\).*|\\1|p' /usr/lib/os-release | tr A-Z a-z)\" ]"
check "edition: update channel neither on nor cleanly switched off (hook 98)" \
      "! grep -q '^Enabled:' $SOSSRC || [ \"\$(grep '^Enabled:' $SOSSRC)\" = 'Enabled: no' ]"
check "simpleos-post-install does not switch the update channel on again" \
      "grep -q 'SOS_SRC=$SOSSRC' /usr/local/sbin/simpleos-post-install && grep -q \"sed -i '/^Enabled: no\\\$/d'\" /usr/local/sbin/simpleos-post-install"
check "edition: data missing in $ED" \
      "[ \"\$(cat $ED/version)\" = '$OSV' ] && grep -qx openbox $ED/packages && ! grep -q calamares $ED/packages &&
       [ -s $ED/skel.history ] && [ -s $ED/system.history ] && [ -f $ED/system/etc/issue ]"
check "edition: re-run hooks wrong (07 must be there, 12 never – it would switch the firewall back on)" \
      "[ -f $ED/hooks/07_launcher_cleanup.hook.chroot ] && [ ! -e $ED/hooks/12_system_services.hook.chroot ]"
check "edition: state of the image missing (new packages/migrations would run on every installed system)" \
      "[ -s /var/lib/simpleos/edition/packages ] && [ -e /var/lib/simpleos/edition/migrations ] && [ -z \"\$(/usr/local/lib/simpleos/edition --todo-packages)\" ]"
check "edition: sign-in step missing" "grep -q '/usr/local/lib/simpleos/edition --user' /etc/X11/Xsession.d/80simpleos-edition"
# Every /etc/skel file of the package in its current version in the history (otherwise homes never get it)
# (#251: read first – a failed dpkg -L checked nothing; and a while loop, so names with spaces are checked too.
# The loop reads a file, not a pipe: a pipe would run it in a subshell and lose check()'s fail=1)
skelfiles=$(mktemp)
dpkg -L simpleos 2>/dev/null | grep '^/etc/skel/' > "$skelfiles"
check "edition: dpkg -L simpleos lists no /etc/skel files" "[ -s $skelfiles ]"
check "edition: the 10-second limit for the session's programs is not in the update package (#266)" \
      "dpkg -L simpleos | grep -qx /etc/systemd/user.conf.d/10-simpleos-timeout.conf"
while IFS= read -r f; do
    [ -f "$f" ] && [ ! -L "$f" ] || continue
    check "edition: $f not in skel.history" "grep -qxF \"\$(sha256sum < \"\$f\" | cut -c1-64)  \${f#/etc/skel/}\" $ED/skel.history"
done < "$skelfiles"
rm -f "$skelfiles"
check "helper: new packages of an edition not installed after the upgrade" \
      "grep -q '^            install_edition_pkgs\$' /usr/local/sbin/simpleos-system-setup && grep -q 'edition_todo)\" ] && apt_pending=1' /usr/local/sbin/simpleos-system-setup"
# A failing Simple OS source (GitHub) must not stop Debian's updates; any other error still counts
ew=$(mktemp -d)
cp "$SETUPLIB" "$ew/fn.sh"
printf 'URIs: https://github.com/x/y/releases/latest/download/\n' > "$ew/src"
cat > "$ew/apt-get" <<'MOCK'
#!/bin/sh
echo "Hit:1 http://deb.debian.org/debian bookworm InRelease"
[ "$M" = deb ] && echo "E: Failed to fetch http://deb.debian.org/debian/dists/bookworm/InRelease  Hash Sum mismatch"
echo "E: The repository 'https://github.com/x/y/releases/latest/download ./ Release' does not have a Release file."
exit 100
MOCK
chmod 0755 "$ew/apt-get"
check "helper: a failing Simple OS source blocks Debian's updates" \
      "M=sos sh -c '. $ew/fn.sh; SOS_SOURCE=$ew/src APT_GET=$ew/apt-get apt_update_once' 2>/dev/null"
check "helper: a Debian error is ignored together with the Simple OS source" \
      "! M=deb sh -c '. $ew/fn.sh; SOS_SOURCE=$ew/src APT_GET=$ew/apt-get apt_update_once' 2>/dev/null"
# Each source on its own (#226, #227) – the lines are apt 2.6's own (bookworm, 2026-12-18): a source that is gone for
# good (removed suite, one day bookworm-backports) is named and skipped, the other updates go on; a source that was
# not reached this time (offline, DNS) is no "up to date" (apt exits 0 then); apt itself failing stops
cat > "$ew/apt-get" <<'MOCK'
#!/bin/sh
case "$M" in
gone) cat <<'OUT'
Get:1 http://deb.debian.org/debian bookworm InRelease [151 kB]
Ign:4 http://deb.debian.org/debian bookworm-backports InRelease
Err:5 http://deb.debian.org/debian bookworm-backports Release
  404  Not Found [IP: 146.75.118.132 80]
Get:6 http://deb.debian.org/debian bookworm/main amd64 Packages [8790 kB]
Reading package lists...
E: The repository 'http://deb.debian.org/debian bookworm-backports Release' does not have a Release file.
OUT
    exit 100 ;;
offline) cat <<'OUT'
Ign:1 http://deb.debian.org/debian bookworm InRelease
Err:1 http://deb.debian.org/debian bookworm InRelease
  Temporary failure resolving 'deb.debian.org'
Err:3 http://deb.debian.org/debian-security bookworm-security InRelease
  Temporary failure resolving 'deb.debian.org'
Reading package lists...
W: Failed to fetch http://deb.debian.org/debian/dists/bookworm/InRelease  Temporary failure resolving 'deb.debian.org'
W: Failed to fetch http://deb.debian.org/debian-security/dists/bookworm-security/InRelease  Temporary failure resolving 'deb.debian.org'
W: Some index files failed to download. They have been ignored, or old ones used instead.
OUT
    exit 0 ;;
security) cat <<'OUT'
Get:1 http://deb.debian.org/debian bookworm InRelease [151 kB]
Err:3 http://deb.debian.org/debian-security bookworm-security InRelease
  Could not connect to deb.debian.org:80 (151.101.2.132), connection timed out
Reading package lists...
W: Failed to fetch http://deb.debian.org/debian-security/dists/bookworm-security/InRelease  Could not connect to deb.debian.org:80 (151.101.2.132), connection timed out
W: Some index files failed to download. They have been ignored, or old ones used instead.
OUT
    exit 0 ;;
github) cat <<'OUT'
Ign:1 https://github.com/x/y/releases/latest/download ./ InRelease
Get:2 http://deb.debian.org/debian bookworm InRelease [151 kB]
Err:1 https://github.com/x/y/releases/latest/download ./ InRelease
  Could not resolve 'github.com'
Reading package lists...
W: Failed to fetch https://github.com/x/y/releases/latest/download/./InRelease  Could not resolve 'github.com'
W: Some index files failed to download. They have been ignored, or old ones used instead.
OUT
    exit 0 ;;
third) cat <<'OUT'
Ign:1 http://repo.dead-host.invalid/apt stable InRelease
Hit:2 http://deb.debian.org/debian bookworm InRelease
Get:3 http://security.debian.org/debian-security bookworm-security InRelease [48.0 kB]
Err:1 http://repo.dead-host.invalid/apt stable InRelease
  Could not resolve 'repo.dead-host.invalid'
Reading package lists...
W: Failed to fetch http://repo.dead-host.invalid/apt/dists/stable/InRelease  Could not resolve 'repo.dead-host.invalid'
W: Some index files failed to download. They have been ignored, or old ones used instead.
OUT
    exit 0 ;;
thirdmirror) cat <<'OUT'
Hit:1 http://mirror.example.net/debian bookworm InRelease
Err:2 http://repo.dead-host.invalid/apt stable InRelease
  Could not resolve 'repo.dead-host.invalid'
Reading package lists...
W: Failed to fetch http://repo.dead-host.invalid/apt/dists/stable/InRelease  Could not resolve 'repo.dead-host.invalid'
W: Some index files failed to download. They have been ignored, or old ones used instead.
OUT
    exit 0 ;;
mirrordown) cat <<'OUT'
Get:1 http://security.debian.org/debian-security bookworm-security InRelease [48.0 kB]
Err:2 http://mirror.example.net/debian bookworm InRelease
  Could not connect to mirror.example.net:80 (192.0.2.7), connection timed out
Reading package lists...
W: Failed to fetch http://mirror.example.net/debian/dists/bookworm/InRelease  Could not connect to mirror.example.net:80 (192.0.2.7), connection timed out
W: Some index files failed to download. They have been ignored, or old ones used instead.
OUT
    exit 0 ;;
thirdoffline) cat <<'OUT'
Err:1 http://deb.debian.org/debian bookworm InRelease
  Temporary failure resolving 'deb.debian.org'
Err:2 http://repo.dead-host.invalid/apt stable InRelease
  Temporary failure resolving 'repo.dead-host.invalid'
Reading package lists...
W: Failed to fetch http://deb.debian.org/debian/dists/bookworm/InRelease  Temporary failure resolving 'deb.debian.org'
W: Failed to fetch http://repo.dead-host.invalid/apt/dists/stable/InRelease  Temporary failure resolving 'repo.dead-host.invalid'
W: Some index files failed to download. They have been ignored, or old ones used instead.
OUT
    exit 0 ;;
portal) cat <<'OUT'
Get:1 http://deb.debian.org/debian bookworm InRelease [80 B]
Get:2 http://repo.dead-host.invalid/apt stable InRelease [80 B]
Err:1 http://deb.debian.org/debian bookworm InRelease
  Clearsigned file isn't valid, got 'NOSPLIT' (does the network require authentication?)
Err:2 http://repo.dead-host.invalid/apt stable InRelease
  Clearsigned file isn't valid, got 'NOSPLIT' (does the network require authentication?)
Reading package lists...
E: Failed to fetch http://deb.debian.org/debian/dists/bookworm/InRelease  Clearsigned file isn't valid, got 'NOSPLIT' (does the network require authentication?)
E: The repository 'http://deb.debian.org/debian bookworm InRelease' is no longer signed.
E: Failed to fetch http://repo.dead-host.invalid/apt/dists/stable/InRelease  Clearsigned file isn't valid, got 'NOSPLIT' (does the network require authentication?)
E: The repository 'http://repo.dead-host.invalid/apt stable InRelease' is not signed.
OUT
    exit 100 ;;
thirdparked) cat <<'OUT'
Hit:1 http://deb.debian.org/debian bookworm InRelease
Get:2 http://repo.dead-host.invalid/apt stable InRelease [80 B]
Err:2 http://repo.dead-host.invalid/apt stable InRelease
  Clearsigned file isn't valid, got 'NOSPLIT' (does the network require authentication?)
Reading package lists...
E: Failed to fetch http://repo.dead-host.invalid/apt/dists/stable/InRelease  Clearsigned file isn't valid, got 'NOSPLIT' (does the network require authentication?)
E: The repository 'http://repo.dead-host.invalid/apt stable InRelease' is not signed.
OUT
    exit 100 ;;
lock) echo "E: Could not get lock /var/lib/apt/lists/lock. It is held by process 4711 (apt-get)"
    exit 100 ;;
esac
MOCK
# apt-cache policy as apt 2.6 prints it: a Debian mirror somebody chose (not on debian.org) and a third-party source
cat > "$ew/apt-cache" <<'MOCK'
#!/bin/sh
cat <<'OUT'
Package files:
 100 /var/lib/dpkg/status
     release a=now
 500 http://repo.dead-host.invalid/apt stable/main amd64 Packages
     release o=Docker,a=stable,l=Docker CE,c=main,b=amd64
     origin repo.dead-host.invalid
 500 http://mirror.example.net/debian bookworm/main amd64 Packages
     release v=12.8,o=Debian,a=stable,n=bookworm,l=Debian,c=main,b=amd64
     origin mirror.example.net
Pinned packages:
OUT
MOCK
chmod 0755 "$ew/apt-get" "$ew/apt-cache"
auo() { M=$1 sh -c ". $ew/fn.sh; SOS_SOURCE=$ew/src APT_GET=$ew/apt-get APT_CACHE=$ew/apt-cache apt_update_once" 2>"$ew/log.$1"; }
check "helper: a removed Debian suite stops every update, also the Simple OS fix (#226)" \
      "auo gone && grep -q 'bookworm-backports' $ew/log.gone"
check "helper: no network counts as checked – 'Your system is up to date' without a check (#227)" \
      "auo offline; [ \$? -eq 1 ]"
check "helper: a security mirror that was not reached counts as checked (#227)" "auo security; [ \$? -eq 1 ]"
check "helper: GitHub not reached this time stops the Debian updates" "auo github"
# Review 2026-12-18: a third-party source that fails on every check (server gone, key expired) – apt 2.6's own lines
check "helper: a dead third-party source makes every check 'could not be checked' although Debian answered" \
      "auo third && grep -q 'not reached: http://repo.dead-host.invalid/apt stable – not a Debian' $ew/log.third"
check "helper: a dead third-party source is ignored although no Debian source answered (offline) (#227)" \
      "auo thirdoffline; [ \$? -eq 1 ] && grep -c 'not reached this time' $ew/log.thirdoffline | grep -qx 2"
check "helper: a Debian mirror outside debian.org is not known as Debian's (apt's Origin) – down = 'up to date' (#227), or a dead third-party source beside it = never checked" \
      "auo mirrordown; [ \$? -eq 1 ] && grep -q 'not reached this time: http://mirror.example.net/debian bookworm' $ew/log.mirrordown && auo thirdmirror && grep -q 'not a Debian' $ew/log.thirdmirror"
check "helper: apt itself failing (lock) counts as usable package lists" "auo lock; [ \$? -eq 2 ]"
# apt_get_update: usable lists -> 0; the time stamp (no new check for 30 minutes) only when everything came
mkdir -p "$ew/bin"; printf '#!/bin/sh\nexit 0\n' > "$ew/bin/sleep"; chmod 0755 "$ew/bin/sleep"
agu() { M=$1 PATH="$ew/bin:$PATH" sh -c ". $ew/fn.sh; apt_wait() { :; }; SOS_SOURCE=$ew/src APT_GET=$ew/apt-get APT_CACHE=$ew/apt-cache APT_STAMP=$ew/stamp.$1
        apt_get_update; rc=\$?; echo \"\$rc \$APT_FRESH\"" 2>/dev/null; }
check "helper: a removed suite stops the update or leaves no time stamp (#226)" "[ \"\$(agu gone)\" = '0 1' ] && [ -e $ew/stamp.gone ]"
check "helper: a dead third-party source leaves no time stamp (two apt-get update at every opening)" "[ \"\$(agu third)\" = '0 1' ] && [ -e $ew/stamp.third ]"
check "helper: time stamp without network – no new check for 30 minutes (#227)" "[ \"\$(agu offline)\" = '0 0' ] && [ ! -e $ew/stamp.offline ]"
# apt's own lines behind the login page of a hotel or train Wi-Fi: every address answers with a web page
check "helper: the login page of a Wi-Fi hotspot counts as a removed Debian source – 'Your system is up to date' without a check" \
      "auo portal; [ \$? -eq 1 ] && grep -q 'not reached this time: http://deb.debian.org/debian bookworm' $ew/log.portal && [ \"\$(agu portal)\" = '0 0' ] && [ ! -e $ew/stamp.portal ]"
check "helper: a third-party source that answers with a web page stops the Debian updates" "auo thirdparked && grep -q 'not a Debian' $ew/log.thirdparked"
check "helper: --refresh reports success although not every source was reached (#227)" \
      "sed -n '/^if \[ \"\$refresh\" -eq 1 \]; then/,/^fi/p' /usr/local/sbin/simpleos-system-setup | grep -q '\"\$APT_FRESH\" = 1 ] || '"
rm -rf "${ew:?}"
# Edition tool: unchanged files follow the edition, changed/deleted ones stay, new ones come, migrations run once
et=$(mktemp -d)
sed -n '/^KEPT=/p;/^log() /p;/^sha() /p;/^install_file() {/,/^}/p;/^merge_file() {/,/^}/p;/^save_base() {/,/^}/p;/^sync_files() {/,/^}/p;/^run_migrations() {/,/^}/p' \
    /usr/local/lib/simpleos/edition > "$et/fn.sh"
echo '_t() { printf "%s" "$1"; }   # translations (#43): English in the test' >> "$et/fn.sh"
mkdir -p "$et/src" "$et/dst" "$et/old" "$et/mig"
for n in same mine gone new pre; do echo "v2 $n" > "$et/src/$n"; done
echo "v1 same" > "$et/dst/same"; echo "my own" > "$et/dst/mine"; echo "pre" > "$et/dst/pre"; echo "pre" > "$et/old/pre"
for n in same mine gone pre; do printf '%s  %s\n' "$(echo "v1 $n" | sha256sum | cut -c1-64)" "$n"; done > "$et/hist"
for n in same mine gone new pre; do printf '%s  %s\n' "$(sha256sum < "$et/src/$n" | cut -c1-64)" "$n"; done >> "$et/hist"
printf '%s  gone\n' "$(echo "v1 gone" | sha256sum | cut -c1-64)" > "$et/state"
esync() { sh -c ". $et/fn.sh; LOG=$et/log; sync_files $et/hist $et/src $et/dst $et/state $et/old"; }
esync || true; esync || true
check "edition: unchanged file not updated" "grep -qx 'v2 same' $et/dst/same"
check "edition: a file the user changed was replaced" "grep -qx 'my own' $et/dst/mine"
check "edition: a file the user deleted came back" "[ ! -e $et/dst/gone ]"
check "edition: a file new in the edition not added" "grep -qx 'v2 new' $et/dst/new"
check "edition: copy of the replaced skel file not counted as unchanged" "grep -qx 'v2 pre' $et/dst/pre"
check "edition: changed file reported again on every run" "[ \$(grep -c 'kept .*/mine' $et/log) -eq 1 ]"
# Home copy changed by a tool at every sign-in (taskbar adds a battery line): the edition's change is merged in,
# the tool's line stays; both in the same place -> unchanged. Base = the version the copy is based on.
mkdir -p "$et/msrc" "$et/mdst" "$et/mbase"
for n in merge clash; do seq 1 20 | sed 's/^/line /' > "$et/mbase/$n"; done
for n in merge clash; do sed 's/^line 15$/line 15 new edition/' "$et/mbase/$n" > "$et/msrc/$n"; done
sed 's/^line 2$/line 2 battery/' "$et/mbase/merge" > "$et/mdst/merge"
sed 's/^line 15$/line 15 mine/' "$et/mbase/clash" > "$et/mdst/clash"
for n in merge clash; do printf '%s  %s\n' "$(sha256sum < "$et/msrc/$n" | cut -c1-64)" "$n"; done > "$et/mhist"
sh -c ". $et/fn.sh; LOG=$et/mlog; sync_files $et/mhist $et/msrc $et/mdst $et/mstate '' $et/mbase" || true
check "edition: the new version was not merged into a home copy a tool had changed" \
      "grep -qx 'line 2 battery' $et/mdst/merge && grep -qx 'line 15 new edition' $et/mdst/merge && cmp -s $et/msrc/merge $et/mbase/merge"
check "edition: a merge overwrote the user's change in the same place" \
      "grep -qx 'line 15 mine' $et/mdst/clash && ! grep -q 'new edition' $et/mdst/clash && ! grep -q '<<<<<<<' $et/mdst/clash"
# #284: a power cut right after the first sign-in leaves the copies in base empty. Merging with an empty base clashes in
# every line: tint2rc counted as "changed in the same places" and never got a new version again. The version of now is
# the base then; the next edition's changes come in
mkdir -p "$et/esrc" "$et/edst" "$et/ebase"
seq 1 20 | sed 's/^/line /' > "$et/esrc/f"; sed 's/^line 2$/line 2 battery/' "$et/esrc/f" > "$et/edst/f"; : > "$et/ebase/f"
eempty() { printf '%s  f\n' "$(sha256sum < "$et/esrc/f" | cut -c1-64)" >> "$et/ehist"; sh -c ". $et/fn.sh; LOG=$et/elog; sync_files $et/ehist $et/esrc $et/edst $et/estate '' $et/ebase"; }
eempty || true
check "edition: the copy a power cut left empty in base stays empty, or the account's file is changed (#284)" \
      "cmp $et/esrc/f $et/ebase/f && grep -qx 'line 2 battery' $et/edst/f && [ \$(wc -l < $et/edst/f) -eq 20 ]"
sed -i 's/^line 15$/line 15 new edition/' "$et/esrc/f"; eempty || true
check "edition: no new version any more after a power cut left base empty (#284)" \
      "grep -qx 'line 2 battery' $et/edst/f && grep -qx 'line 15 new edition' $et/edst/f"
# the sign-in step writes to the disk what it made (#284: 34 files were empty after a cut 9 s after the first sign-in)
mkdir -p "$et/eshare/migrations/user" "$et/ehome" "$et/ebin"; echo 9.9 > "$et/eshare/version"; : > "$et/eshare/skel.history"
printf '#!/bin/sh\necho 1000\n' > "$et/ebin/id"; printf '#!/bin/sh\necho "$*" >> %s/synced\n' "$et" > "$et/ebin/sync"; chmod 0755 "$et/ebin/id" "$et/ebin/sync"
euser() { rm -f "$et/synced"; env -i HOME="$et/ehome" PATH="$et/ebin:/usr/bin:/bin" SIMPLEOS_EDITION_SHARE="$et/eshare" SIMPLEOS_EDITION_STATE="$et/esys" \
              /usr/local/lib/simpleos/edition --user; for _ in 1 2 3 4 5; do [ -e "$et/synced" ] && break; sleep 0.1; done; }
check "edition: --user does not write its files to the disk (#284)" \
      "euser && [ -s $et/ehome/.local/state/simpleos/edition ] && grep -qx -- '-f $et/ehome/.local/state/simpleos' $et/synced"
check "edition: --user writes to the disk at every sign-in, also without anything new (the empty document template is no damage)" \
      "d='Templates/Text Document.txt' && [ -e \"/etc/skel/\$d\" ] && [ ! -s \"/etc/skel/\$d\" ] && mkdir -p $et/ehome/.local/state/simpleos/base/Templates &&
       : > \"$et/ehome/.local/state/simpleos/base/\$d\" && euser && [ ! -e $et/synced ]"
printf '%s  .config/tint2/tint2rc\n' "$(sha256sum < /etc/skel/.config/tint2/tint2rc | cut -c1-64)" > "$et/eshare/skel.history"; euser
check "edition: a copy in base that is empty after a power cut waits for the next edition, whose changes are lost then (#284)" \
      "b=$et/ehome/.local/state/simpleos/base/.config/tint2/tint2rc && cmp \$b /etc/skel/.config/tint2/tint2rc && echo '# battery' >> $et/ehome/.config/tint2/tint2rc &&
       : > \$b && euser && cmp \$b /etc/skel/.config/tint2/tint2rc && tail -n 1 $et/ehome/.config/tint2/tint2rc | grep -qx '# battery'"
check "edition: the log does not say that an empty copy in base was made again (#284)" \
      "grep -q 'tint2rc.* was empty' $et/ehome/.cache/simpleos-edition.log"
check "edition: an empty copy in base whose file the user deleted or replaced by a link: the whole comparison at every sign-in" \
      "b=$et/ehome/.local/state/simpleos/base/.config/tint2/tint2rc t=$et/ehome/.config/tint2/tint2rc && : > \$b && rm \$t && euser && [ ! -e $et/synced ] && [ ! -e \$t ] &&
       ln -s /etc/skel/.config/tint2/tint2rc \$t && euser && [ ! -e $et/synced ] && [ -L \$t ]"
printf '#!/bin/sh\necho 1 >> %s/ran\n' "$et" > "$et/mig/010-old"
chmod 0755 "$et/mig/010-old"
emig() { sh -c ". $et/fn.sh; LOG=$et/log; run_migrations $et/mig $et/done"; }
emig || true
check "edition: a fresh account ran old migrations" "[ ! -e $et/ran ] && grep -qx 010-old $et/done"
printf '#!/bin/sh\necho 2 >> %s/ran\n' "$et" > "$et/mig/020-new"
printf '#!/bin/sh\nexit 1\n' > "$et/mig/030-fails"
chmod 0755 "$et/mig/020-new" "$et/mig/030-fails"
emig || true; emig || true  # 030-fails fails on purpose (set -e)
check "edition: a new migration did not run exactly once" "[ \"\$(cat $et/ran)\" = 2 ]"
check "edition: a failed migration counts as done" "! grep -qx 030-fails $et/done && ! emig"
rm -rf "${et:?}"

# #224: a Debian update of a launcher, autostart entry or Papirus fires a dpkg trigger -> edition --hooks runs the
# re-run hooks again (only them – no files, no migrations)
eh=$(mktemp -d); mkdir -p "$eh/hooks" "$eh/migrations/system"
printf '1.2.4\n' > "$eh/version"
printf '#!/bin/sh\necho ran >> %s/hook.out\n' "$eh" > "$eh/hooks/07_x.hook.chroot"
printf '#!/bin/sh\necho ran >> %s/mig.out\n' "$eh" > "$eh/migrations/system/010-x"; chmod 0755 "$eh/migrations/system/010-x"
check "edition --hooks does not run the re-run hooks (alone) for a dpkg trigger (#224)" \
      "SIMPLEOS_EDITION_SHARE=$eh SIMPLEOS_EDITION_LOG=$eh/log /usr/local/lib/simpleos/edition --hooks /usr/share/applications &&
       [ \"\$(cat $eh/hook.out)\" = ran ] && [ ! -e $eh/mig.out ] && grep -q 'hook 07_x.hook.chroot: ok' $eh/log &&
       grep -q 'dpkg trigger: /usr/share/applications' $eh/log"
rm -rf "${eh:?}"

# #224: the boot splash is a theme of our own – Debian's "spinner" stays as it is, and its updates do not touch our colors
pt=$(mktemp -d); mkdir -p "$pt/themes/spinner" "$pt/mock" "$pt/share/hooks" "$pt/state"
h3=/usr/share/simpleos/edition/hooks/03_plymouth.hook.chroot
cp /usr/share/plymouth/themes/spinner/animation-0001.png "$pt/themes/spinner/"
sed 's/^\(Background[A-Za-z]*Color\)=.*/\1=0x000000/' /usr/share/plymouth/themes/spinner/spinner.plymouth > "$pt/themes/spinner/spinner.plymouth"
echo debian > "$pt/themes/spinner/watermark.png"
printf '#!/bin/sh\necho "$*" >> %s/chosen\nprintf "[Daemon]\\nTheme=%%s\\n" "$1" > %s/conf\n' "$pt" "$pt" > "$pt/mock/plymouth-set-default-theme"
printf '#!/bin/sh\necho "$*" >> %s/initramfs\n[ ! -e %s/fail ]\n' "$pt" "$pt" > "$pt/mock/update-initramfs"; chmod 0755 "$pt"/mock/*
splash() { PATH="$pt/mock:$PATH" SIMPLEOS_PLYMOUTH_THEMES="$pt/themes" SIMPLEOS_PLYMOUTH_CONF="$pt/conf" "$@"; }
before=$(cat "$pt"/themes/spinner/* | sha256sum)
check "boot splash: no theme of its own with our colors, logo and pictures, or Debian's folder changed (#224)" \
      "splash sh $h3 && grep -qx 'BackgroundStartColor=0x1e1e2e' $pt/themes/simpleos/simpleos.plymouth &&
       grep -qx 'BackgroundEndColor=0x1e1e2e' $pt/themes/simpleos/simpleos.plymouth &&
       grep -qx 'ImageDir=$pt/themes/simpleos' $pt/themes/simpleos/simpleos.plymouth &&
       cmp -s /usr/share/simpleos/plymouth/watermark.png $pt/themes/simpleos/watermark.png &&
       [ -s $pt/themes/simpleos/animation-0001.png ] && [ \"\$(cat $pt/themes/spinner/* | sha256sum)\" = '$before' ] &&
       [ \"\$(cat $pt/chosen)\" = simpleos ]"
printf '[Daemon]\nTheme=spinner\n' > "$pt/conf"; rm -f "$pt/chosen"
check "boot splash: a system with 'spinner' (up to 1.2.3) does not change over, or a theme the user chose is replaced (#224)" \
      "splash sh $h3 && [ \"\$(cat $pt/chosen)\" = simpleos ] && rm $pt/chosen &&
       splash sh $h3 && [ ! -e $pt/chosen ] &&
       printf '[Daemon]\nTheme=solar\n' > $pt/conf && splash sh $h3 && [ ! -e $pt/chosen ]"
printf '1.2.4\n' > "$pt/share/version"; cp "$h3" "$pt/share/hooks/"
trig() { SIMPLEOS_EDITION_SHARE="$pt/share" SIMPLEOS_EDITION_STATE="$pt/state" SIMPLEOS_EDITION_LOG="$pt/log" \
    splash /usr/local/lib/simpleos/edition --hooks /usr/share/plymouth/themes/spinner; }
check "boot splash: initramfs not renewed exactly when the splash changed, or not again after a failure (#224)" \
      "touch $pt/fail && trig && [ ! -e $pt/state/plymouth ] && rm $pt/fail &&
       trig && [ \"\$(wc -l < $pt/initramfs)\" = 2 ] && trig && [ \"\$(wc -l < $pt/initramfs)\" = 2 ] &&
       cp $pt/themes/spinner/animation-0001.png $pt/themes/spinner/animation-0002.png &&
       trig && [ \"\$(wc -l < $pt/initramfs)\" = 3 ] && [ -e $pt/themes/simpleos/animation-0002.png ]"
rm -rf "${pt:?}"
check "boot splash: the chosen theme of the image is not ours, or a picture of it is missing (#224)" \
      "[ \"\$(plymouth-set-default-theme)\" = simpleos ] && grep -qx 'Name=Simple OS' /usr/share/plymouth/themes/simpleos/simpleos.plymouth &&
       cmp -s /usr/share/simpleos/plymouth/watermark.png /usr/share/plymouth/themes/simpleos/watermark.png &&
       [ -s /usr/share/fonts/truetype/dejavu/DejaVuSans.ttf ] && [ -s /usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf ]"
check "package simpleos: no trigger for an update of Debian's splash pictures (#224)" \
      "grep -qx 'interest-noawait /usr/share/plymouth/themes/spinner' /var/lib/dpkg/info/simpleos.triggers"
