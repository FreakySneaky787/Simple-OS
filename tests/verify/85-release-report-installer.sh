# ==== Release: os-release (package simpleos), bug reports (simpleos-report), installer links ====
# os-release: Simple OS version, protected from base-files updates via dpkg-divert, /etc/os-release as a link
check "os-release: /etc/os-release is not Simple OS" "grep -qx 'ID=simpleos' /etc/os-release && grep -qx 'NAME=\"Simple OS\"' /etc/os-release"
check "os-release: /etc/os-release is not a link to /usr/lib/os-release" "[ \"\$(readlink /etc/os-release)\" = ../usr/lib/os-release ]"
check "os-release: no diversion (a base-files update would bring Debian back)" \
      "[ \"\$(dpkg-divert --truename /usr/lib/os-release)\" = /usr/lib/os-release.debian ]"
check "os-release: not diverted by the package simpleos (its updates would not bring the new version)" \
      "[ \"\$(dpkg-divert --listpackage /usr/lib/os-release)\" = simpleos ]"
# The code name stands in os-release only; it must be the Debian underneath (third-party install scripts, the build, About)
check "os-release: VERSION_CODENAME is not that of the Debian underneath (trixie)" \
      "grep -qx 'VERSION_CODENAME=trixie' /etc/os-release && grep -q '^13\.' /etc/debian_version"
check "About: 'Based on Debian …' does not name the Debian underneath" \
      "PYTHONPATH=/usr/local/lib/simpleos/python python3 -B -c 'from simpleos import os_release as o; print(*o.debian())' | grep -qx '13 trixie' &&
       printf 'VERSION_CODENAME=forky\n' > $VERIFY_TMP/osr && echo forky/sid > $VERIFY_TMP/dv &&
       [ \"\$(SIMPLEOS_OS_RELEASE=$VERIFY_TMP/osr SIMPLEOS_DEBIAN_VERSION=$VERIFY_TMP/dv PYTHONPATH=/usr/local/lib/simpleos/python python3 -B -c 'from simpleos import os_release as o; print(o.debian())')\" = \"('', 'forky')\" ]"
check "os-release: BUG_REPORT_URL missing" "grep -qE '^BUG_REPORT_URL=\"https://[^\"]+/issues\"\$' /etc/os-release"
check "os-release: HOME_URL missing" "grep -qE '^HOME_URL=\"https://' /etc/os-release"
for k in productUrl supportUrl knownIssuesUrl releaseNotesUrl; do
    check "Calamares branding: $k empty" "grep -qE '^ +$k: +\"https://' /etc/calamares/branding/simpleos/branding.desc"
done
# Colors of the list of steps on the left: Calamares passes over a name it does not know without a word. 3.3 (Debian 13) has
# other names than 3.2 – black on black, only the current step could be read. The names come from its own template
cal_style() { sed -n '/^style:/,/^[a-z]/s/^  *\([A-Za-z]*\) *:.*/\1/p' "$1/branding.desc" | sort; }
check "Installer: the colors of the list of steps have other names than this version of Calamares knows" \
      "[ -n \"\$(cal_style /usr/share/calamares/branding/default)\" ] &&
       [ \"\$(cal_style /etc/calamares/branding/simpleos)\" = \"\$(cal_style /usr/share/calamares/branding/default)\" ]"
check "Calamares: supportUrl does not match BUG_REPORT_URL" \
      "[ \"\$(sed -n 's/^ *supportUrl: *\"\\(.*\\)\"/\\1/p' /etc/calamares/branding/simpleos/branding.desc)\" = \"\$(sed -n 's/^BUG_REPORT_URL=\"\\(.*\\)\"/\\1/p' /etc/os-release)\" ]"

# License: notice with the source code address, base-files provides the GPL text
check "license notice /usr/share/doc/simpleos/copyright missing" \
      "grep -q 'GNU General Public License' /usr/share/doc/simpleos/copyright && grep -q 'https://github.com/' /usr/share/doc/simpleos/copyright"
check "GPL-3 text missing (/usr/share/common-licenses/GPL-3)" "[ -s /usr/share/common-licenses/GPL-3 ]"

RP=/usr/local/bin/simpleos-report
RPH=/usr/local/sbin/simpleos-report-helper
for f in $RP $RPH; do
    check "$f missing or not executable" "[ -x $f ]"   # no chmod before it (#251: then it could never fail)
    check "$f: shell syntax error" "sh -n $f"
done
check "Polkit: action org.simpleos.report missing" \
      "sed -n '/action id=\"org.simpleos.report\"/,/<\/action>/p' /usr/share/polkit-1/actions/org.simpleos.power-tools.policy | grep -q 'exec.path\">$RPH<'"
check "Report helper: no exit 0 as root or sections missing" "out=\$($RPH 2>&1) && echo \"\$out\" | grep -q '^--- Errors, this boot:' && echo \"\$out\" | grep -q '^--- Recent package changes:'"
check "Report helper: accepts arguments" "$RPH --x >/dev/null 2>&1; [ \$? -eq 2 ]"
check "launcher simpleos-report.desktop missing" "grep -qx 'Exec=$RP' /usr/share/applications/simpleos-report.desktop"
for home in /etc/skel /home/simple; do
    [ -f "$home/.config/openbox/menu.xml" ] || continue
    check "menu.xml: Help → Report a Problem missing in $home" \
          "grep -A1 '<item label=\"Report a Problem\"' '$home/.config/openbox/menu.xml' | grep -qF '<command>$RP</command>'"
done

rt=$(mktemp -d)
mkdir -p "$rt/mock" "$rt/home/.cache" "$rt/desk"
# Address: GitHub -> …/issues/new with a template; no address -> exit 1; other page unchanged
printf 'NAME="Simple OS"\nPRETTY_NAME="Simple OS v1.0"\nBUG_REPORT_URL="https://github.com/example/simple-os/issues"\n' > "$rt/osr-gh"
printf 'NAME="Simple OS"\n' > "$rt/osr-none"
printf 'BUG_REPORT_URL="https://bugs.example.org/simpleos"\n' > "$rt/osr-other"
u=$(HOME="$rt/home" SIMPLEOS_REPORT_OSRELEASE="$rt/osr-gh" $RP --url 2>/dev/null)
check "Report: GitHub address without /new and template ($u)" \
      "case '$u' in 'https://github.com/example/simple-os/issues/new?body='*'What%20happened'*'Simple%20OS%20v1.0'*) true ;; *) false ;; esac"
check "Report: without BUG_REPORT_URL not exit 1" "HOME=$rt/home SIMPLEOS_REPORT_OSRELEASE=$rt/osr-none $RP --url >/dev/null 2>&1; [ \$? -eq 1 ]"
check "Report: other page changed" "[ \"\$(HOME=$rt/home SIMPLEOS_REPORT_OSRELEASE=$rt/osr-other $RP --url)\" = https://bugs.example.org/simpleos ]"

# Redaction: names, computer, Wi-Fi, addresses, serial numbers removed – version numbers, times, PCI IDs stay
cat > "$rt/mock/id" <<'MOCK'
#!/bin/sh
[ "$1" = -un ] && { echo aaron; exit 0; }
exec /usr/bin/id "$@"
MOCK
printf '#!/bin/sh\necho aarons-thinkbook\n' > "$rt/mock/hostname"
# "getent passwd aaron" and "getent passwd" (all accounts, #233): bob is another account, www-data a system one
printf '#!/bin/sh\necho "aaron:x:1000:1000:Aaron Example,,,:/home/aaron:/bin/bash"\n[ $# -eq 1 ] || exit 0\necho "bob:x:1001:1001:Bobby Tables,,,:/home/bob:/bin/bash"\necho "www-data:x:33:33:www-data:/var/www:/usr/sbin/nologin"\n' > "$rt/mock/getent"
mkdir -p "$rt/homes/carol" "$rt/homes/simple"
printf '#!/bin/sh\ncase "$*" in *"--escape no"*) c="Cafe: Guest" ;; *) c="Cafe\\\\: Guest" ;; esac\nprintf "FRITZ!Box 7590 XY\\n%%s\\nWired connection 1\\nlo\\n" "$c"\n' > "$rt/mock/nmcli"
chmod 0755 "$rt/mock/"*
cat > "$rt/in" <<'IN'
log: /home/aaron/.cache/simpleos-wifi.log user aaron logged in (Aaron Example) on aarons-thinkbook
connected to FRITZ!Box 7590 XY via wlp0s20f3 a4:5E:60:12:34:56 bt 00-1A-7D-DA-71-13
wireplumber: (bluez_output.90_7A_58_E9_D9_5F.1-23) running -> error
inet 192.168.178.23/24 gw 10.0.0.1 DHCPACK from 192.168.1.1.
inet6 fe80::1c2d:3eff:fe4f:5a6b%wlp0s20f3 and 2a02:8106:21:4f00::1/64
usb 1-2: SerialNumber: 4C530001230817116183 mail aaron.example@example.org
Requested-By: bob (1001) sudo: Bobby: 3 incorrect password attempts; Tables wrote /home/carol/notes.txt
Example only, guest Wi-Fi Cafe: Guest up
keep: Simple OS v1.0 simple-os /home/simple alsa-topology-conf 1.2.5.1-2 v1.2.3.4 127.0.0.1 ::1
keep: 12:34:56 00:02.0 VGA [8086:a7a0] Mesa 22.3.6 Wired connection 1 aaronson firmware 1.2.3.4.5 www-data
IN
# HOME=/home/aaron only for the redaction (the path must disappear) – its log goes to $rt: with ~/.cache it created
# /home/aaron/.cache (root's) in every image since 1.0, and an account named "aaron" could never sign in (migration 110)
SIMPLEOS_REPORT_HOMES=$rt/homes XDG_CACHE_HOME=$rt/cache HOME=/home/aaron PATH="$rt/mock:/usr/bin:/bin" $RP --redact < "$rt/in" > "$rt/out" 2>/dev/null
for bad in aaron Aaron aarons-thinkbook FRITZ a4:5E 00-1A-7D 90_7A_58 192.168.178.23 10.0.0.1 192.168.1.1 fe80:: 2a02:8106 \
           4C530001230817116183 example.org bob Bobby Tables carol Example 'Cafe: Guest'; do
    check "Report redaction: '$bad' still there" "! grep -v '^keep:' $rt/out | grep -qF '$bad'"
done
for good in 'Simple OS v1.0' 'simple-os' '/home/simple ' '1.2.5.1-2' 'v1.2.3.4' '127.0.0.1' ' ::1' '12:34:56' '00:02.0 VGA' \
            '[8086:a7a0]' 'Mesa 22.3.6' 'Wired connection 1' 'aaronson' '1.2.3.4.5' 'DHCPACK from <ip>.' '/home/<user>/.cache' \
            'user <user> logged in (<name>) on <hostname>' 'connected to <network> via' 'bluez_output.XX:XX:XX:XX:XX:XX.1-23' \
            'Requested-By: <user> (1001)' 'wrote /home/<user>/notes.txt' 'www-data'; do
    check "Report redaction: '$good' changed" "grep -qF -- '$good' $rt/out"
done

# Window: Rofi, browser, pkexec, notifications simulated. PICK = chosen row ("-" = Esc)
cat > "$rt/mock/rofi" <<'MOCK'
#!/bin/sh
cat > "$RT/rofi.rows"
[ "$PICK" = - ] && exit 1
echo "$PICK"
MOCK
printf '#!/bin/sh\necho "$LC_ALL" > "$RT/lang"\necho "$*" >> "$RT/browser"\n' > "$rt/mock/simpleos-browser"
printf '#!/bin/sh\necho "$*" >> "$RT/notify"\n' > "$rt/mock/notify-send"
printf '#!/bin/sh\necho "$*" >> "$RT/pkexec"\n[ -n "$PKEXEC_RC" ] && exit "$PKEXEC_RC"\necho "Errors, this boot: kernel oops at 192.168.0.9"\n' > "$rt/mock/pkexec"
printf '#!/bin/sh\necho "$LC_ALL" > "$RT/lang"\ntouch "$RT/thunar"\n' > "$rt/mock/thunar"
chmod 0755 "$rt/mock/"*
# rcase description PICK os-release "variables" "condition"
rcase() {
    rm -rf "${rt:?}/st" "$rt/desk"; mkdir -p "$rt/st" "$rt/desk"
    rc=0
    # shellcheck disable=SC2086
    env -i HOME="$rt/home" TMPDIR="$rt" RT="$rt/st" PICK="$2" SIMPLEOS_REPORT_OSRELEASE="$rt/$3" SIMPLEOS_REPORT_DIR="$rt/desk" \
        PATH="$rt/mock:/usr/local/bin:/usr/bin:/bin" $4 sh $RP >"$rt/st/out" 2>&1 || rc=$?
    # browser and file manager start in the background (setsid)
    rw=0; while [ $rw -lt 20 ] && [ ! -e "$rt/st/browser" ] && [ ! -e "$rt/st/thunar" ]; do sleep 0.2; rw=$((rw + 1)); done
    check "simpleos-report [$1]: exit code $rc instead of 0" "[ $rc -eq 0 ]"
    check "simpleos-report [$1]" "$5"
}
rcase "menu" - osr-gh "" \
      'grep -q "Create report" $rt/st/rofi.rows && grep -q "without system logs" $rt/st/rofi.rows &&
       grep -q "issue page only" $rt/st/rofi.rows && [ $(grep -c . $rt/st/rofi.rows) -eq 4 ] && [ -z "$(ls $rt/desk)" ]'
rcase "menu without an address: no page entry" - osr-none "" '! grep -q "issue page" $rt/st/rofi.rows && [ $(grep -c . $rt/st/rofi.rows) -eq 3 ]'
rcase "with system logs" 0 osr-gh "" \
      'f=$(ls $rt/desk/simpleos-report-*.txt) && grep -q "==== Simple OS ====" $f && grep -q "kernel oops at <ip>" $f &&
       grep -qx "/usr/local/sbin/simpleos-report-helper" $rt/st/pkexec && grep -q "^https://github.com/example/simple-os/issues/new?body=" $rt/st/browser &&
       grep -q "Saved on your desktop: simpleos-report-" $rt/st/notify && grep -q "Drag this file" $rt/st/notify'
rcase "password cancelled" 0 osr-gh "PKEXEC_RC=126" \
      'f=$(ls $rt/desk/simpleos-report-*.txt) && grep -q "no password entered" $f && grep -q "without system logs" $rt/st/notify'
rcase "without system logs" 1 osr-gh "" \
      'f=$(ls $rt/desk/simpleos-report-*.txt) && grep -q "==== Computer ====" $f && [ ! -e $rt/st/pkexec ] && [ -s $rt/st/browser ]'
rcase "without an address: only save, open the folder" 1 osr-none "" \
      '[ -n "$(ls $rt/desk/simpleos-report-*.txt)" ] && [ ! -e $rt/st/browser ] && [ -e $rt/st/thunar ] && grep -q "Saved on your desktop" $rt/st/notify'
check "simpleos-report: the file manager starts in English (LC_ALL=C, #274)" '[ -z "$(cat $rt/st/lang)" ]'
rcase "browser in the session's language (#274)" 2 osr-gh "LC_ALL=de_DE.UTF-8" '[ "$(cat $rt/st/lang)" = de_DE.UTF-8 ]'
rcase "page only" 2 osr-gh "" '[ -z "$(ls $rt/desk)" ] && grep -q "^https://github.com/example/simple-os/issues/new" $rt/st/browser'
rcase "cancel" 3 osr-gh "" '[ -z "$(ls $rt/desk)" ] && [ ! -e $rt/st/browser ] && [ ! -e $rt/st/pkexec ]'
rm -rf "${rt:?}"

# Live session without passwords (hook 16): polkit lets the live user through, the installation removes the rule
LR=/etc/polkit-1/rules.d/49-simpleos-live.rules
check "live: polkit asks the live user for a password (rule missing)" \
      "grep -q 'subject.user == \"simple\" && subject.local && subject.active' $LR && grep -q 'polkit.Result.YES' $LR && [ \"\$(stat -c %a $LR)\" = 644 ]"
check "simpleos-post-install leaves the live polkit rule on the installed system" \
      "grep -q 'rm -f .*$LR' /usr/local/sbin/simpleos-post-install"
# #136: before anything that can fail (set -e) – otherwise sudo without a password and autologin for "simple" stayed
check "simpleos-post-install removes the live user's rights only after commands that can fail" \
      "awk '/^rm -f .*simple-nopasswd/ { r = NR; exit } END { exit !r }' /usr/local/sbin/simpleos-post-install &&
       [ \$(grep -n 'simple-nopasswd.*49-simpleos-live.rules' /usr/local/sbin/simpleos-post-install | grep -v ':#' | head -n 1 | cut -d: -f1) -lt \
         \$(grep -n '^[a-z/]' /usr/local/sbin/simpleos-post-install | grep -v -e ':set ' -e ':export ' -e ':rm -f /etc/lightdm' | head -n 1 | cut -d: -f1) ] &&
       grep -q '^rm -f .*01_autologin.conf .*simple-nopasswd' /usr/local/sbin/simpleos-post-install"
check "polkit: rules.d permissions changed (Debian 13: root:polkitd 0750 – otherwise polkitd cannot read our rules)" \
      "[ \"\$(stat -c '%a %U:%G' /etc/polkit-1/rules.d)\" = '750 root:polkitd' ]"

# Installer links (Calamares runs as root): open in the live user's browser, not as root (hook 15)
check "installer links: root does not open http(s) via open-as-user (browsers refuse to run as root)" \
      "[ \"\$(env -i HOME=/root PATH=/usr/bin:/bin xdg-mime query default x-scheme-handler/https)\" = simpleos-open-as-user.desktop ] &&
       grep -qx 'Exec=/usr/local/lib/simpleos/open-as-user %u' /root/.local/share/applications/simpleos-open-as-user.desktop &&
       [ -x /usr/local/lib/simpleos/open-as-user ] && [ \"\$(stat -c %a /root)\" = 700 ]"
check "simpleos-post-install does not remove the installer link handler" \
      "grep -q 'rm -f /root/.config/mimeapps.list' /usr/local/sbin/simpleos-post-install"
# #193: the installer's texts – corrected translations (tools/calamares-l10n.sh) for exactly the installed Calamares
# (they replace its whole built-in translation), and a computer name that is not made from the DMI model
CL=/usr/share/calamares/lang
check "Installer: corrected de/fr translations missing, or made for another Calamares version (tools/calamares-l10n.sh)" \
      "[ -s $CL/calamares_de.qm ] && [ -s $CL/calamares_fr.qm ] &&
       [ \"\$(cat $CL/CALAMARES_VERSION)\" = \"\$(dpkg-query -W -f '\${Version}' calamares | sed 's/-[^-]*\$//')\" ]"
check "Installer: Swiss 'Grösse' or an instruction ('Ersetze …') in the German texts, a missing space in the French ones (#193)" \
      "python3 -c \"import sys
q = open('$CL/calamares_de.qm', 'rb').read(); f = open('$CL/calamares_fr.qm', 'rb').read()
has = lambda d, t: t.encode('utf-16-be') in d
assert has(q, 'Eine Partition durch %1 <strong>ersetzen</strong>') and not has(q, '<strong>Ersetze</strong>') and has(q, 'Größe') and not has(q, 'Grösse')
assert has(f, '(%n secondes)') and not has(f, 'plusieurs secondes')
assert has(q, 'regelmäßig') and has(f, 'à côté</strong> d’un autre') and not has(f, 'à côté</strong>d')\""
# Every setting of ours is one this Calamares knows (3.3 dropped some of 3.2 without a word). It ships the schema of
# its Python modules only; the "finished" page has new names for the restart since 3.2.4
check "Installer: bootloader.conf has a setting this Calamares does not know" \
      "sch=\$(ls /usr/lib/*/calamares/modules/bootloader/bootloader.schema.yaml) && [ -s \"\$sch\" ] &&
       for k in \$(sed -n 's/^\([A-Za-z]*\):.*/\1/p' /etc/calamares/modules/bootloader.conf); do grep -qE \"^    \$k: \" \$sch || { echo \"unknown: \$k\" >&2; false; break; }; done"
check "Installer: the slideshow imports a QML module that is not installed – the installation would show an empty page" \
      "Q=\$(ls -d /usr/lib/*/qt6/qml) && [ -d \"\$Q/QtQml\" ] && for m in \$(sed -n 's/^import \([A-Za-z.]*\).*/\1/p' /etc/calamares/branding/simpleos/show.qml /usr/share/calamares/qml/calamares/slideshow/*.qml | sort -u); do
           d=\$(echo \$m | tr . /); [ -e \$Q/\$d/qmldir ] || [ -e /usr/share/calamares/qml/\$d/qmldir ] || { echo \"missing: \$m\" >&2; false; break; }; done"
# Calamares 3.3 takes an empty password when nothing forbids it (Debian's own "nonempty" is ignored there)
check "Installer: accepts an account without a password (users.conf minLength)" \
      "python3 -c \"import re; t = open('/etc/calamares/modules/users.conf').read()
m = re.search(r'^passwordRequirements:\\n    minLength: +([0-9]+)', t, re.M); assert m and int(m.group(1)) >= 1\""
check "Installer: computer name suggested from the DMI model (users.conf hostname template, #193)" \
      "grep -qx '    template: \"\${first}-pc\"' /etc/calamares/modules/users.conf && grep -qx 'setRootPassword: false' /etc/calamares/modules/users.conf"
