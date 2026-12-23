# ---- Security (#252): what keeps the live rights off updated systems, polkit defaults and rules, APT trust, owners
#      and modes of what runs as root. Each check reads the real files of the image, none a code line.

# The live session's rights (passwordless sudo, autologin, the polkit rule of hook 16) must never reach an installed
# system through the update package: one dropped EXCLUDE line in tools/build_deb.sh would give every updated system a
# passwordless sudo rule for a user named "simple"
sec_pkg=$(mktemp)
dpkg -L simpleos > "$sec_pkg" 2>/dev/null
check "security: dpkg -L simpleos lists nothing (the checks below would pass for any package)" "grep -q '^/usr/local/' $sec_pkg"
for p in /etc/sudoers.d/simple-nopasswd /etc/lightdm/lightdm.conf.d/01_autologin.conf /etc/polkit-1/rules.d/49-simpleos-live.rules; do
    check "security: the update package ships the live session's $p" "! grep -qxF '$p' $sec_pkg"
done
check "security: the update package re-runs a live-only hook (01 user setup or 16 no password) on installed systems" \
      "[ -d /usr/share/simpleos/edition/hooks ] && [ -z \"\$(ls /usr/share/simpleos/edition/hooks | grep -E '^(01|16)_')\" ]"
rm -f "$sec_pkg"

# polkit defaults of every Simple OS action: allow_active = auth_admin_keep (or stricter), allow_any and
# allow_inactive = auth_admin (or no) – before, allow_any/allow_inactive were checked nowhere and system-setup's
# allow_active not at all
check "security: a Simple OS polkit action lets someone through without the admin password (defaults)" \
      "python3 -c '
import glob, sys, xml.etree.ElementTree as ET
ok_active, ok_other, n, bad = {\"auth_admin_keep\", \"auth_admin\", \"no\"}, {\"auth_admin\", \"no\"}, 0, []
for f in glob.glob(\"/usr/share/polkit-1/actions/org.simpleos.*.policy\"):
    for a in ET.parse(f).getroot().iter(\"action\"):
        n += 1
        d = a.find(\"defaults\")
        v = {k: (d.findtext(k) or \"\").strip() if d is not None else \"\" for k in (\"allow_any\", \"allow_inactive\", \"allow_active\")}
        if v[\"allow_active\"] not in ok_active or v[\"allow_any\"] not in ok_other or v[\"allow_inactive\"] not in ok_other:
            bad.append((a.get(\"id\"), v))
assert n >= 6 and not bad, (n, bad)'"

# polkit rules: only the known files in /etc/polkit-1/rules.d, the folder readable for polkitd's group (Debian 13:
# root:polkitd 0750; otherwise it reads no rule at all – the chvt denial of GHSA-h8vj-xf6h-2h2j would be off), and each file balanced (polkitd skips a file
# with a syntax error as a whole). No JavaScript engine in the image: brackets and strings outside comments.
check "security: /etc/polkit-1/rules.d not root:polkitd with mode 750 (polkitd would read no rule)" \
      "[ \"\$(stat -c %U:%G:%a /etc/polkit-1/rules.d)\" = root:polkitd:750 ]"
check "security: an unknown file in /etc/polkit-1/rules.d" \
      "[ -z \"\$(ls -A /etc/polkit-1/rules.d | grep -vxE '49-simpleos-live.rules|50-simpleos-no-session-switch.rules|50-simpleos-update-refresh.rules')\" ]"
sec_js=$(mktemp)
cat > "$sec_js" <<'PY'
import glob, os, re, stat
files = glob.glob("/etc/polkit-1/rules.d/*simpleos*.rules")
assert len(files) >= 2, files
for f in files:
    st = os.stat(f)
    assert st.st_uid == 0 and stat.S_IMODE(st.st_mode) == 0o644, (f, oct(st.st_mode))
    src = open(f).read()
    out, i, stack, pairs = [], 0, [], {")": "(", "]": "[", "}": "{"}
    while i < len(src):                         # comments and strings out, then the brackets
        if src.startswith("//", i):
            i = src.find("\n", i) if "\n" in src[i:] else len(src)
        elif src.startswith("/*", i):
            j = src.find("*/", i + 2)
            assert j >= 0, (f, "open comment")
            i = j + 2
        elif src[i] in "\"'":
            q, i = src[i], i + 1
            while i < len(src) and src[i] != q:
                assert src[i] != "\n", (f, "open string")
                i += 2 if src[i] == "\\" else 1
            assert i < len(src), (f, "open string")
            i += 1
        else:
            out.append(src[i]); i += 1
    for ch in out:
        if ch in "([{":
            stack.append(ch)
        elif ch in pairs:
            assert stack and stack.pop() == pairs[ch], (f, "bracket")
    assert not stack and "polkit.addRule" in "".join(out), (f, stack)
PY
check "security: a polkit rule of Simple OS is not root's 0644 or has unbalanced brackets/quotes (polkitd skips it)" \
      "python3 $sec_js"
# the check itself: a rule with one bracket too many must fail
mkdir -p "$sec_js.d"; printf 'polkit.addRule(function(a, s) { // }\n if (a.id == "x}") { return "y"; }\n});\n' > "$sec_js.d/ok.rules"
printf 'polkit.addRule(function(a, s) {\n if (a.id == "x") { return "y"; }\n);\n' > "$sec_js.d/bad.rules"
check "security: the polkit rule check passes a broken rule or fails a good one" \
      "sed 's#/etc/polkit-1/rules.d/\\*simpleos\\*.rules#$sec_js.d/ok.rules#; s#>= 2#>= 1#; s#st.st_uid == 0 and ##' $sec_js > $sec_js.ok.py && python3 $sec_js.ok.py &&
       sed 's#/etc/polkit-1/rules.d/\\*simpleos\\*.rules#$sec_js.d/bad.rules#; s#>= 2#>= 1#; s#st.st_uid == 0 and ##' $sec_js > $sec_js.bad.py && ! python3 $sec_js.bad.py 2>/dev/null"
rm -rf "$sec_js" "$sec_js.d" "$sec_js.ok.py" "$sec_js.bad.py"

# APT trust: every source signed, none trusted without a signature, no apt option that allows unsigned packages, and
# Simple OS's key is the one in docs/MAINTAINING.md (any key passed before)
# While the image is built, live-build adds its own local archive of packages.chroot (packages.list:
# "deb [ trusted=yes ] file:/root/packages ./") and its 00secure (the options set to "false") – it removes both when
# the build ends; only that exact line is not counted
check "security: an APT source is trusted without a signature (trusted=yes / Trusted: yes) or has no Signed-By" \
      "! grep -rsiE '^[[:space:]]*Trusted:[[:space:]]*yes|\\[[^]]*trusted=yes' /etc/apt/sources.list /etc/apt/sources.list.d/ |
         grep -qvx '/etc/apt/sources.list.d/packages.list:deb \\[ trusted=yes \\] file:/root/packages \\./' &&
       (for s in /etc/apt/sources.list.d/*.sources; do grep -q '^Signed-By: /usr/share/keyrings/' \"\$s\" || exit 1; done)"
# #273: a "deb" line of a .list file needs signed-by= too, or it must be Debian's own archive (its keys are the only ones
# in trusted.gpg.d, next check) or live-build's local one from above
check "security: a line in sources.list(.d) is neither Debian's nor signed-by= a key of its own (#273)" \
      "! cat /etc/apt/sources.list /etc/apt/sources.list.d/*.list 2>/dev/null | grep -E '^[[:space:]]*deb(-src)?[[:space:]]' |
         grep -vxF 'deb [ trusted=yes ] file:/root/packages ./' | grep -vE '^[^]]*signed-by=/usr/share/keyrings/' |
         grep -vE '^deb(-src)? +https?://(deb|security|ftp|archive)\\.debian\\.org/' | grep ."
check "security: a key that every APT source may use is not from Debian's keyring package (trusted.gpg, trusted.gpg.d, #273)" \
      "[ ! -s /etc/apt/trusted.gpg ] && ls /etc/apt/trusted.gpg.d/*.asc >/dev/null &&
       ! find /etc/apt/trusted.gpg.d -type f | while read -r f; do dpkg -S \"\$f\" 2>/dev/null | grep -q '^debian-archive-keyring: ' || echo \"\$f\"; done | grep ."
check "security: an apt option allows unsigned or insecure repositories" \
      "! grep -rqsiE '(AllowUnauthenticated|AllowInsecureRepositories|AllowDowngradeToInsecureRepositories)[\\\" ]*(true|yes|1)|allow-insecure=yes' /etc/apt/apt.conf /etc/apt/apt.conf.d/ /etc/apt/sources.list /etc/apt/sources.list.d/"
check "security: Simple OS's archive key is not the one published in docs/MAINTAINING.md, or not the only one" \
      "gh=\$(mktemp -d) && GNUPGHOME=\$gh gpg --batch --quiet --with-colons --show-keys /usr/share/keyrings/simpleos-archive-keyring.asc 2>/dev/null |
       awk -F: '\$1 == \"fpr\" { print \$10 }' > \$gh/fpr; [ \"\$(cat \$gh/fpr)\" = F5F717EBB8B4F37249E6902281DBEC50266B69EB ]; r=\$?; rm -rf \"\$gh\"; [ \$r -eq 0 ]"

# What runs as root, or decides what runs as root, belongs to root and is not writable by group or others
# (dpkg --verify compares content, not modes)
check "security: a file that runs as root (or a polkit/sudo/udev/Xsession file) not root's or group/world-writable" \
      "[ -z \"\$(find /usr/local/sbin /usr/local/bin /usr/local/lib/simpleos /usr/lib/systemd/system-sleep /usr/share/polkit-1/actions \\
                  /etc/sudoers.d /etc/udev/rules.d /etc/X11/Xsession.d /etc/polkit-1/rules.d /etc/systemd/system \\
                  -mindepth 1 \\( ! -user root -o -perm /022 \\) ! -type l -print 2>/dev/null | head -n 5)\" ]"
check "security: a sudoers file is not 0440 or does not parse" \
      "(for f in /etc/sudoers.d/*; do [ \"\$(stat -c %a \"\$f\")\" = 440 ] || exit 1; done) && visudo -cq"
