# ---- Graphics/firmware for new laptops (e.g. Intel Core 5 210H, Raptor Lake 0xA7AA): kernel from bookworm-backports
#      (6.1 does not know the graphics -> 800x600), firmware 2025 incl. firmware-intel-graphics, microcode; a fixed
#      firmware list instead of live-build's automatic selection (tools/lb_config.sh --firmware-chroot false)
new_sandbox
for pkg in firmware-misc-nonfree firmware-intel-graphics firmware-intel-misc firmware-amd-graphics firmware-iwlwifi \
           firmware-realtek firmware-mediatek firmware-sof-signed firmware-cirrus intel-microcode amd64-microcode \
           wireless-regdb bluez-firmware; do
    check "package $pkg not installed (package list 40-hardware)" "dpkg-query -W -f='\${Status}' $pkg 2>/dev/null | grep -q 'install ok installed'"
done
KV=$(ls /lib/modules 2>/dev/null | sort -V | tail -n 1)
check "kernel: not exactly one installed (/lib/modules: $(ls /lib/modules 2>/dev/null | tr '\n' ' '))" "[ \$(ls /lib/modules | wc -l) -eq 1 ]"
check "kernel $KV does not know Intel Raptor Lake 0xA7AA (Core 5 210H) – the screen would stay at 800x600" \
      "modinfo -k '$KV' -F alias i915 2>/dev/null | grep -qi 'd0000A7AA'"
check "kernel $KV is not from bookworm-backports (>= 6.12)" \
      "printf '%s\n' 6.12 '$KV' | sort -V -C"
check "i915 firmware for Alder/Raptor Lake missing (adlp_dmc, adlp_guc_70)" \
      "ls /lib/firmware/i915/adlp_dmc.bin* /lib/firmware/i915/adlp_guc_70.bin* >/dev/null 2>&1"
PIN=/etc/apt/preferences.d/simpleos-backports.pref
check "APT pinning for the backports kernel/firmware missing in the system" \
      "grep -q '^Package: linux-image-\*' $PIN && grep -q '^Package: firmware-\*' $PIN && grep -q 'n=bookworm-backports' $PIN"
# The NVIDIA GSP firmware must match the driver version from Bookworm: apt takes the FIRST matching pin entry ->
# the firmware-nvidia-gsp exception before "firmware-*" (otherwise 535.216 from backports, nvidia-driver 535.309 not installable)
check "APT pinning: the exception for firmware-nvidia-gsp is not BEFORE 'firmware-*' (apt takes the first entry)" \
      "[ \$(grep -n '^Package: firmware-nvidia-gsp\$' $PIN | cut -d: -f1) -lt \$(grep -n '^Package: firmware-\*' $PIN | cut -d: -f1) ]"
check "firmware-nvidia-gsp installed from backports (does not match nvidia-driver from Bookworm)" \
      "! dpkg-query -W -f='\${Version}' firmware-nvidia-gsp 2>/dev/null | grep -q bpo"
# (only meaningful with downloaded package lists – without lists nothing would have a candidate)
if ls /var/lib/apt/lists/*_Packages >/dev/null 2>&1; then
    check "APT pinning: kernel/firmware candidate not from backports or NVIDIA 535 not from Bookworm" \
          "ok=1; for p in linux-image-amd64 firmware-misc-nonfree firmware-intel-graphics; do v=\$(apt-cache policy \$p | sed -n 's/^  Candidate: //p'); case \"\$v\" in *bpo*) ;; *) ok=0 ;; esac; done;
           v=\$(apt-cache policy firmware-nvidia-gsp | sed -n 's/^  Candidate: //p'); case \"\$v\" in *bpo*|''|'(none)') ok=0 ;; esac; [ \$ok = 1 ]"
fi
check "firmware ballast of live-build's automatic selection in the image (Raspberry Pi, astronomy, conflicting package)" \
      "! dpkg-query -W -f='\${Status} \${Package}\n' raspi-firmware libsbig4 libfishcamp1 indi-dsi firmware-realtek-rtl8723cs-bt 2>/dev/null | grep -q 'install ok installed'"
# Secure Boot in the INSTALLED system: shim + signed GRUB, Calamares calls grub-install with --uefi-secure-boot
check "Secure Boot: shim/signed GRUB missing (the installed system did not start with Secure Boot)" \
      "[ -e /usr/lib/shim/shimx64.efi.signed ] && [ -e /usr/lib/grub/x86_64-efi-signed/grubx64.efi.signed ] && command -v mokutil >/dev/null"
check "Secure Boot: Calamares does not call grub-install via simpleos-grub-install" \
      "grep -qx 'grubInstall: \"/usr/local/sbin/simpleos-grub-install\"' /etc/calamares/modules/bootloader.conf && [ -x /usr/local/sbin/simpleos-grub-install ]"
gi=$(mktemp -d); printf '#!/bin/sh\necho "grub-install $*"\n' > "$gi/grub-install"; chmod 0755 "$gi/grub-install"
check "Secure Boot: simpleos-grub-install does not set --uefi-secure-boot (UEFI) or changes BIOS calls" \
      "[ \"\$(PATH=$gi:\$PATH sh /usr/local/sbin/simpleos-grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=simpleos --force 2>/dev/null | tail -n 1)\" = 'grub-install --uefi-secure-boot --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=simpleos --force' ] &&
       [ \"\$(PATH=$gi:\$PATH sh /usr/local/sbin/simpleos-grub-install --target=i386-pc /dev/sda)\" = 'grub-install --target=i386-pc /dev/sda' ]"
rm -rf "${gi:?}"
check "broadcom-sta-dkms (wl) does not build with kernel 6.12: DKMS adjustment missing" \
      "grep -q 'linux/unaligned.h' /etc/dkms/broadcom-sta.conf && grep -q 'asm/unaligned.h>#<linux/unaligned.h' /etc/dkms/broadcom-sta.conf && grep -q 'linux/unaligned.h>#<asm/unaligned.h' /etc/dkms/broadcom-sta.conf"
SYSCTL=/etc/sysctl.d/99-simpleos-perf.conf
for kv in 'vm.swappiness = 100' 'vm.page-cluster = 0' 'vm.vfs_cache_pressure = 50' 'vm.max_map_count = 1048576'; do
    check "sysctl '$kv' missing in $SYSCTL" "grep -qxF '$kv' $SYSCTL"
done

# Setup Wizard: office/gaming pages, root helper via pkexec + polkit action, browser choice without sudo
POLICY=/usr/share/polkit-1/actions/org.simpleos.system-setup.policy
check "polkit action missing" "[ -f $POLICY ]"
check "polkit action: XML invalid" "python3 -c 'import sys, xml.dom.minidom as m; m.parse(sys.argv[1])' $POLICY 2>/dev/null"
check "polkit action does not point to the helper" "grep -q '>/usr/local/sbin/simpleos-system-setup<' $POLICY"
check "helper: shell syntax error" "sh -n /usr/local/sbin/simpleos-system-setup"
check "helper does not reject invalid options" \
      "env SIMPLEOS_SETUP_ARGCHECK=1 SIMPLEOS_SETUP_DRYRUN=1 /usr/local/sbin/simpleos-system-setup --office evil >/dev/null 2>&1; [ \$? -eq 2 ]"
# #126: optional components – all off by default, one helper call, a failed extra is no error screen (exit 3)
# what the pages need – as functions of the loaded wizard, wherever they live (connect_wifi: simpleos.network, #199)
check "wizard: a page or network function missing" \
      "env SIMPLEOS_WIZARD_DRYRUN=1 python3 -c \"$WZ; missing = [n for n in ('connect_wifi', 'network_state', 'wifi_networks') if not callable(getattr(w, n, None))]
missing += [n for n in ('page_network', 'refresh_network', 'page_office', 'page_components', 'page_progress', 'system_changes') if not callable(getattr(w.Wizard, n, None))]
assert not missing, missing\""
check "wizard: optional components not SOS Bridge, Gaming Support, Developer Tools with their helper arguments" \
      "env SIMPLEOS_WIZARD_DRYRUN=1 python3 -c \"$WZ; assert [(k, n, a) for k, n, _d, _s, a in w.COMPONENTS] == [('bridge', 'SOS Bridge', '--bridge'), ('gaming', 'Gaming Support', '--gaming'), ('devtools', 'Developer Tools', '--devtools')]; assert w.STEPS[w.EXTRAS_PAGE] == 'Extras' and len(w.STEPS) == 7\" 2>/dev/null"
# #274: a default browser that is not one of the three (Brave, Chrome) – the page showed Firefox ESR as chosen
mkdir -p "$wt/brave/applications"
printf '[Desktop Entry]\nType=Application\nName=Brave\nExec=brave %%U\n' > "$wt/brave/applications/brave-browser.desktop"
check "wizard: the Browser page shows Firefox as chosen although another browser is the default (#274)" \
      "env SIMPLEOS_WIZARD_DRYRUN=1 XDG_DATA_DIRS=$wt/brave python3 -c \"$WZ
from unittest.mock import MagicMock
def shown(browser):
    s = MagicMock(); s.browser = browser; w.Wizard.page_browser(s)
    options, current = s.option_card.call_args[0][:2]
    assert current == browser
    return [row[:2] for row in options]
three = [row[:2] for row in w.state.BROWSERS]
assert shown('brave-browser.desktop') == [('brave-browser.desktop', 'Brave')] + three, shown('brave-browser.desktop')
assert shown('gone.desktop')[0] == ('gone.desktop', 'gone') and shown('chromium.desktop') == three
assert w.system_changes('brave-browser.desktop', 'brave-browser.desktop', 'none', {}) == []\" 2>/dev/null"
# #250: Firefox is removed only when the browser was changed in this run; Next after a failed Wi-Fi password goes on
check "wizard: running it again with Chromium already the default removes Firefox (#250)" \
      "env SIMPLEOS_WIZARD_DRYRUN=1 python3 -c \"$WZ
w.state.is_installed = lambda d: True
f = w.removes_firefox
assert not f('chromium.desktop', 'chromium.desktop') and f('chromium.desktop', 'firefox-esr.desktop') and not f('firefox-esr.desktop', 'chromium.desktop')
assert w.system_changes('chromium.desktop', 'chromium.desktop', 'none', {}) == []
assert w.system_changes('chromium.desktop', 'firefox-esr.desktop', 'none', {}) == ['--browser', 'chromium', '--purge-firefox']\" 2>/dev/null"
cat > "$wt/wiznext.py" <<'WIZNEXT'
from types import SimpleNamespace as N
calls = []
row = N(network=("Home", True, False))
def page(failed, busy_after=False):
    s = N(page=w.NETWORK_PAGE, net_busy=False, net_failed=failed, net_then_next=False, skip_network=False,
          net_list=N(get_selected_row=lambda: row), net_password=N(get_visible=lambda: True, get_text=lambda: "wrong"))
    s.on_network_connect = lambda _w: (calls.append("connect"), setattr(s, "net_busy", busy_after))
    s.go_to = lambda p: calls.append(("go", p))
    s.finish = lambda: calls.append("finish")
    return s
s = page(("Home", "wrong")); w.Wizard.on_next(s, None)
assert calls == [("go", w.NETWORK_PAGE + 1)], calls          # the password that just failed: Next goes on
calls.clear(); s = page(None, busy_after=True); w.Wizard.on_next(s, None)
assert calls == ["connect"] and s.net_then_next, calls        # a new password: connect first, then on
calls.clear(); s = page(None, busy_after=False); w.Wizard.on_next(s, None)
assert calls == ["connect"] and not s.net_then_next, calls    # nothing started: no jump later
WIZNEXT
check "wizard: Next keeps retrying a Wi-Fi password that just failed, or a connect that never started jumps later (#250)" \
      "env SIMPLEOS_WIZARD_DRYRUN=1 python3 -c \"$WZ; exec(open('$wt/wiznext.py').read())\" 2>/dev/null"
rm -f "$wt/wiznext.py"
check "simpleos.progress.follow: lines, the last one without a newline, exit code, or a missing program wrong (#250)" \
      "python3 -B -c 'import sys; sys.path.insert(0, \"/usr/local/lib/simpleos/python\"); from simpleos.progress import follow
got = []
rc = follow([\"sh\", \"-c\", \"echo STEP: one; sleep 0.3; printf half; sleep 0.2; echo \\\" line\\\"; echo err >&2; printf tail; exit 3\"], got.append)
assert rc == 3 and got == [\"STEP: one\", \"half line\", \"err\", \"tail\"], (rc, got)
assert follow([\"/nonexistent\"], got.append) == 127'"
# A full disk: Python finds no usable temporary folder, and the Software Center could not even remove an app to make room
# (1.2.3 could) – the output goes to the session's runtime folder, which is in memory
mkdir -p "$wt/run-follow"
check "progress.follow(): needs room on the disk – on a full one the Software Center cannot remove an app" \
      "XDG_RUNTIME_DIR=$wt/run-follow TMPDIR=/nonexistent python3 -I -c '
import sys, tempfile
sys.path.insert(0, \"/usr/local/lib/simpleos/python\")
def full(*a, **k): raise FileNotFoundError(2, \"No usable temporary directory found in [/tmp]\")
tempfile._get_default_tempdir = full
from simpleos import progress, failure
got = []
assert progress.follow([\"echo\", \"hello\"], got.append) == 0 and got == [\"hello\"], got
with progress.Feed(\"t\", \"d\") as feed: feed.write(\"x\")
assert failure.reason(\"[Errno 2] No usable temporary directory found in [/tmp]\") == \"space\"' && [ -z \"\$(ls -A $wt/run-follow)\" ]"
# #269: flathub-install writes Flatpak's lines with "tee -a /dev/fd/N" (the file opened again) – what the helper itself
# prints after that must still arrive, and in order
check "simpleos.progress.follow: lines after a part that opened the output again (tee -a, Flatpak apps) are lost (#269)" \
      "python3 -B -c 'import sys; sys.path.insert(0, \"/usr/local/lib/simpleos/python\"); from simpleos.progress import follow
got = []
rc = follow([\"sh\", \"-c\", \"echo STEP: one; exec 4>&1; (echo PROGRESS: 10; echo PROGRESS: 100) | tee -a /dev/fd/4 >/dev/null; echo OPTIONAL-FAILED: Gaming Support; echo STEP: Done\"], got.append)
assert rc == 0 and got == [\"STEP: one\", \"PROGRESS: 10\", \"PROGRESS: 100\", \"OPTIONAL-FAILED: Gaming Support\", \"STEP: Done\"], (rc, got)'"
cat > "$wt/wizrun.py" <<'WIZRUN'
# run_helper when the output file cannot be made (disk full): the wizard ends with an error, not "Waiting for …" (#269)
import types
from simpleos.wizard import window
done, lines = [], []
def broken(*_a, **_k):
    raise OSError(28, "No space left on device")
window.follow, window.DRYRUN = broken, False
window.GLib = types.SimpleNamespace(idle_add=lambda f, *a: f(*a))
s = types.SimpleNamespace(append_log=lines.append, helper_done=done.append)
w.Wizard.run_helper(s, ["true"])
assert done == [1] and any("No space left" in x for x in lines), (done, lines)
WIZRUN
check "wizard: stays on 'Waiting for your password' when the helper's output file cannot be made (#269)" \
      "python3 -B -c \"$WZ; exec(open('$wt/wizrun.py').read())\" 2>/dev/null"
rm -f "$wt/wizrun.py"
# (Gaming Support in the Software Center asks first: part 45)
# "Remove Firefox ESR?" answered No: the wizard goes on without --purge-firefox (Yes: with it)
check "wizard: Firefox is removed although 'Remove Firefox ESR?' was answered No, or not after Yes (#250)" \
      "env SIMPLEOS_WIZARD_DRYRUN=1 python3 -B -c \"$WZ
from unittest.mock import MagicMock
from simpleos.wizard import window
window.run = lambda *a, **k: None
w.state.is_installed = lambda d: True
window.threading = MagicMock()
def finish(yes):
    s = MagicMock(browser='chromium.desktop', initial_browser='firefox-esr.desktop', office='none', components={}, mode='dark', accent='blue')
    s.removes_firefox = lambda: w.Wizard.removes_firefox(s)
    s.system_changes = lambda: w.Wizard.system_changes(s)
    s.confirm_firefox_removal = lambda: yes
    window.threading.reset_mock()
    w.Wizard.finish(s)
    t = window.threading.Thread
    return t.call_args.kwargs['args'][0] if t.called else []
assert '--purge-firefox' in finish(True), finish(True)
assert '--purge-firefox' not in finish(False), finish(False)\" 2>/dev/null"
check "helper: Firefox removal still purges what autoremove finds (#250)" \
      "! grep -v '^ *#' /usr/local/sbin/simpleos-system-setup | grep -q 'autoremove --purge'"
# #207: one list of what Simple OS offers (/usr/share/simpleos/components). The root helper keeps its own package lists
# (it must not trust a file it reads as root) – every "system" row's argument and packages must be in it
check "components: a helper argument or a system row's package is not in the root helper (#207)" \
      "awk -F'\t' '!/^#/ && \$6 != \"-\" { print \$6 } !/^#/ && \$3 == \"system\" { n = split(\$5, p, \"+\"); for (i = 1; i <= n; i++) print p[i] }' /usr/share/simpleos/components |
       sed 's/^flatpak://' | tr ' ' '\n' | sort -u > $wt/comp-words && [ \$(wc -l < $wt/comp-words) -ge 5 ] &&
       ! while read -r word; do case \$word in --*) grep -q -- \"\$word)\" /usr/local/sbin/simpleos-system-setup ;; *) grep -qw -- \"\$word\" /usr/local/sbin/simpleos-system-setup ;; esac || echo \$word; done < $wt/comp-words | grep ."
check "components: the Software Center, the Setup Wizard or SOS Bridge do not read the one list (#207)" \
      "env SIMPLEOS_WIZARD_DRYRUN=1 python3 -c \"$PYLOAD; import sys
s = load('s', '$SC'); w = load('w', '$WIZ'); a = load('a', '/usr/local/bin/simpleos-windows-app'); from simpleos import components as c
assert [x[0] for x in s.CATALOG] == [r['key'] for r in c.ROWS] and len(s.CATALOG) >= 20
assert {k: arg for k, _n, _d, _s, arg in w.COMPONENTS} == {r['wizard']: r['helper'] for r in c.ROWS if r['wizard']}
assert dict((k, d) for k, _n, _s, d in w.OFFICE)['onlyoffice'] == c.BY_KEY['onlyoffice']['desktop']
assert a.NATIVE == c.native() and {k for _p, _n, k in a.NATIVE} <= set(c.BY_KEY)\" 2>/dev/null"
check "helper: optional components not reported or not exit 3" \
      "grep -q '^optional_fail() {' /usr/local/sbin/simpleos-system-setup && grep -q 'echo \"OPTIONAL-FAILED: \$1\"' /usr/local/sbin/simpleos-system-setup &&
       grep -q 'optional_fail \"SOS Bridge\"' /usr/local/sbin/simpleos-system-setup && grep -q 'optional_fail \"Developer Tools\"' /usr/local/sbin/simpleos-system-setup &&
       grep -q 'optional_fail \"Gaming Support\"' /usr/local/sbin/simpleos-system-setup && grep -q '^    exit 3\$' /usr/local/sbin/simpleos-system-setup"
check "helper: Gaming Support without game controllers (steam-devices)" "grep -q 'aptget install steam-installer steam-libs-i386 steam-devices' /usr/local/sbin/simpleos-system-setup"
# #85: .exe/.msi -> SOS Bridge (simpleos-windows-app), the help page, the right-click action
WA=/usr/local/bin/simpleos-windows-app
# #175: the second try of a menu entry that opened nothing looks at THIS program, not at any open Windows program
wal=$(mktemp -d)
printf 'L\000\000\000junk\000C:\\Program Files\\Notepad++\\notepad++.exe\000' > "$wal/n.lnk"
check "Windows programs: the program of a shortcut not found (second try off whenever any program runs, #175)" \
      "python3 -c \"$PYLOAD; a = load('a', '$WA'); assert a.lnk_exe('$wal/n.lnk') == 'notepad++.exe', a.lnk_exe('$wal/n.lnk'); assert a.lnk_exe('/nonexistent.lnk') == ''\" 2>/dev/null"
# #261: a shortcut is a menu entry by what it opens – not a document/web link/help file, no uninstaller, not Windows'
# own viewer, not a second way into the same .exe – in every language; the word list only when the target is unreadable
cat > "$wal/keep.py" <<'KEEP'
import os, struct, sys
a = load("a", "/usr/local/bin/simpleos-windows-app")
d = sys.argv[1]
def lnk(file, target, args="", icon="", wide=False):
    # [MS-SHLLINK]: header (flags HasLinkInfo, IsUnicode, HasArguments/HasIconLocation), LinkInfo as Wine writes it
    # (header 0x1C, VolumeID, the ANSI path, an empty suffix; wide: also the Unicode path, header 0x24), string data
    # (UTF-16, count + text)
    flags = 0x02 | 0x80 | (0x20 if args else 0) | (0x40 if icon else 0)
    head = struct.pack("<I16sI", 0x4C, b"\0" * 16, flags) + b"\0" * 52
    path = target.encode("cp1252", "replace") + b"\0"
    volume = struct.pack("<IIII", 17, 3, 0, 16) + b"\0"
    header = 0x24 if wide else 0x1C
    local = header + len(volume)
    suffix = local + len(path)
    upath = target.encode("utf-16-le") + b"\0\0" if wide else b""
    body = volume + path + b"\0" + upath
    info = struct.pack("<IIIIII", header, 1, header, local, 0, suffix)
    if wide:
        info += struct.pack("<II", suffix + 1, 0)
    info = struct.pack("<I", 4 + len(info) + len(body)) + info + body
    strings = b"".join(struct.pack("<H", len(t)) + t.encode("utf-16-le") for t in (args, icon) if t)
    p = os.path.join(d, file + ".lnk"); open(p, "wb").write(head + info + strings); return p
cases = {"ShareX": lnk("a", r"C:\Program Files\ShareX\ShareX.exe"),
         "ShareX (copy)": lnk("b", r"C:\Program Files\ShareX\ShareX.exe"),
         "ShareX (Abgesicherter Modus)": lnk("c", r"C:\Program Files\ShareX\ShareX.exe", "-safemode"),
         "Désinstaller Foo": lnk("d", r"C:\Program Files\Foo\unins000.exe"),
         "Foo Handbuch": lnk("e", r"C:\Program Files\Foo\manual.chm", icon=r"C:\Program Files\Foo\foo.exe"),
         "Foo Ayuda": lnk("f", r"C:\Windows\hh.exe", r"C:\Program Files\Foo\foo.chm"),
         "Foo": lnk("g", r"C:\Program Files\Foo.Bar Baz\foo.exe"),
         "Website": lnk("h", r"C:\Program Files\Foo\website.url"),
         "Support Tool": lnk("i", r"C:\Program Files\Foo\support.exe"),
         "Suite Writer": lnk("j", r"C:\Program Files\Suite\suite.exe", "--writer"),
         "Suite Calc": lnk("k", r"C:\Program Files\Suite\suite.exe", "--calc"),
         # #270: a version number in the folder, the same file name in two folders, uninstallers with other names
         "Java": lnk("l", r"C:\Program Files\Java\jdk-17.0.12+7\bin\javaw.exe"),
         "MyApp": lnk("m", r"C:\Program Files\MyApp-1.10-x64\MyApp.exe"),
         "My Game": lnk("n", r"C:\Program Files\My.Game_v2\game.exe"),
         "Game One": lnk("o", r"C:\Games\One\Launcher.exe"),
         "Game Two": lnk("p", r"C:\Games\Two\Launcher.exe"),
         "Bar": lnk("q", r"C:\Program Files\Bar\uninstall bar.exe"),
         "Baz": lnk("s", r"C:\Program Files\Baz\baz-uninstall.exe"),
         "Qt Maintenance Tool": lnk("t", r"C:\Qt\MaintenanceTool.exe"),
         "Remove it (Uninstall)": lnk("u", r"C:\Program Files\Bar\cleanup.exe"),
         "Браузер": lnk("v", r"C:\Program Files\Браузер\браузер.exe", icon=r"C:\Program Files\B\browser.ico"),
         "Калькулятор": lnk("w", r"C:\Program Files\Калькулятор\calc.exe", wide=True),
         # 1.2.3 had them in the menu: batch files, old .com programs, a console that a batch file sets up
         "GIS": lnk("aa", r"C:\GIS\bin\gis.bat"), "Ruby": lnk("ab", r"C:\Ruby\bin\irb.cmd"), "Old Game": lnk("ac", r"C:\GAMES\GAME.COM"),
         "Node Prompt": lnk("ad", r"C:\windows\system32\cmd.exe", r'/k "C:\Program Files\nodejs\nodevars.bat"'),
         "Command Prompt": lnk("ae", r"C:\windows\system32\cmd.exe"),
         "Foo on the Web": lnk("af", r"C:\windows\system32\cmd.exe", "/c start https://www.example.com/foo"),
         "Remove GIS": lnk("ag", r"C:\GIS\uninstall.bat"),
         "Readme": os.path.join(d, "r.lnk"), "Editor": os.path.join(d, "x.lnk"), "Viewer": os.path.join(d, "y.lnk")}
for name in ("Readme", "Editor", "Viewer"):
    open(cases[name], "wb").write(b"L\0\0\0unreadable")
assert a.lnk_parts(cases["Foo"]) == (r"c:\program files\foo.bar baz\foo.exe", ""), a.lnk_parts(cases["Foo"])
assert a.lnk_parts(cases["Java"])[0].endswith(r"\jdk-17.0.12+7\bin\javaw.exe"), a.lnk_parts(cases["Java"])
assert a.lnk_parts(cases["Suite Calc"])[1] == "--calc" and a.lnk_parts(cases["Foo Handbuch"])[0].endswith("manual.chm")
assert a.lnk_parts(cases["Браузер"]) == ("", ""), "not in the code page: unknown, not the icon"
assert a.lnk_parts(cases["Калькулятор"])[0] == r"c:\program files\калькулятор\calc.exe", a.lnk_parts(cases["Калькулятор"])
assert a.lnk_parts("/nonexistent.lnk") == a.lnk_parts("/dev/null") == ("", "")
kept = sorted(n for n, _p in a.keep_programs({f"e{i}": c for i, c in enumerate(cases.items())}).values())
want = sorted(["Foo", "ShareX", "Suite Calc", "Suite Writer", "Support Tool", "Java", "MyApp", "My Game", "Game One",
               "Game Two", "Браузер", "Калькулятор", "Editor", "Viewer", "GIS", "Ruby", "Old Game", "Node Prompt"])
assert kept == want, sorted(set(kept) ^ set(want))
KEEP
check "SOS Bridge: a shortcut that is no program (uninstaller, help, web link, a second way into the same .exe) in the menu, or a program left out (#261)" \
      "python3 -c \"$PYLOAD; exec(open('$wal/keep.py').read())\" $wal"
# #270: names with a line break only Python knows (U+2028) are skipped, a bottle that lost its bottle.yml gets its own
# text (not "check your connection"), and the log is cut down while a program still runs
cat > "$wal/more.py" <<'MORE'
import sys
from pathlib import Path
a = load("a", "/usr/local/bin/simpleos-windows-app")
d = Path(sys.argv[1])
a.BOTTLES_DATA, a.LOG = d / "bottles-data", d / "wa.log"
a.log = lambda _t: None
folder = a.BOTTLES_DATA / "bottles" / a.BOTTLE
menu = folder / "drive_c/ProgramData/Microsoft/Windows/Start Menu/Programs"
assert "internet" in a.setup_failed_text()[1] and not a.bottle_damaged()
menu.mkdir(parents=True)
(menu / "Good.lnk").write_bytes(b"x"); (menu / "a\u2028Exec=x.lnk").write_bytes(b"x"); (menu / "b\u0085c.lnk").write_bytes(b"x")
assert [n for n, _p in a.start_menu_shortcuts().values()] == ["Good"], a.start_menu_shortcuts()
title, text = a.setup_failed_text()
assert a.bottle_damaged() and str(folder) in text and "internet" not in text, text
(folder / "bottle.yml").write_text("x")
assert not a.bottle_damaged()
a.TRIM_EVERY = 0.2
with a.log_file() as out:
    assert a.run_logged(["sh", "-c", "head -c 3000000 /dev/zero | tr '\\0' 'x' | fold -w 100; sleep 1; echo end; exit 5"], out) == 5
assert a.LOG.stat().st_size < 1000000 and a.LOG.read_text().endswith("end\n"), a.LOG.stat().st_size
MORE
check "SOS Bridge: a name with U+2028 in the menu, no own text for a damaged bottle, or the log grows without limit while a program runs (#270)" \
      "python3 -c \"$PYLOAD; exec(open('$wal/more.py').read())\" $wal"
rm -rf "$wal"
wexe=$(mktemp --suffix=.exe)
check "Windows programs: tool missing or Python error" "[ -x $WA ] && $PYSYNTAX $WA"
check "Windows programs: Bottles installed -> not opened there" "[ \"\$(SIMPLEOS_WA_INSTALLED=1 python3 $WA --decide $wexe)\" = open ]"
check "Windows programs: Bottles missing -> SOS Bridge not offered" "[ \"\$(SIMPLEOS_WA_INSTALLED=0 python3 $WA --decide $wexe)\" = offer ]"
check "Windows programs: missing file not reported" "SIMPLEOS_WA_INSTALLED=1 python3 $WA --decide /nonexistent.exe | grep -q '^error:'"
wdir=$(mktemp -d); : > "$wdir/SteamSetup.exe"; : > "$wdir/MediaCreationTool_22H2.exe"; : > "$wdir/npp.8.7.Installer.x64.exe"
check "Windows programs: SteamSetup.exe not pointed to the Simple OS Steam" "[ \"\$(SIMPLEOS_WA_INSTALLED=1 python3 $WA --decide $wdir/SteamSetup.exe)\" = 'native steam' ]"
check "Windows programs: Media Creation Tool not called Windows-only" "[ \"\$(SIMPLEOS_WA_INSTALLED=1 python3 $WA --decide $wdir/MediaCreationTool_22H2.exe)\" = windows-only ]"
check "Windows programs: an ordinary installer (Notepad++) not run with SOS Bridge" "[ \"\$(SIMPLEOS_WA_INSTALLED=1 python3 $WA --decide $wdir/npp.8.7.Installer.x64.exe)\" = open ]"
# #190: the kernel and EFI programs start like a Windows program (MZ/PE header): their own file types (glob beats the
# header) keep the file manager from offering SOS Bridge, and SOS Bridge itself says "not a Windows program"
printf 'MZ' > "$wdir/vmlinuz-6.1.0-28-amd64"; head -c 200 /dev/zero >> "$wdir/vmlinuz-6.1.0-28-amd64"; printf 'PE\000\000' >> "$wdir/vmlinuz-6.1.0-28-amd64"
cp "$wdir/vmlinuz-6.1.0-28-amd64" "$wdir/grubx64.efi"; cp "$wdir/vmlinuz-6.1.0-28-amd64" "$wdir/setup.exe"
cp "$wdir/setup.exe" "$wdir/SETUP2.EXE"   # the ending in capitals (the file was missing: its test could not fail)
check "SOS Bridge: the Linux kernel / an EFI program not refused, or setup.exe refused (#190)" \
      "[ \"\$(SIMPLEOS_WA_INSTALLED=1 python3 $WA --decide $wdir/vmlinuz-6.1.0-28-amd64)\" = not-windows ] &&
       [ \"\$(SIMPLEOS_WA_INSTALLED=1 python3 $WA --decide $wdir/grubx64.efi)\" = not-windows ] &&
       [ \"\$(SIMPLEOS_WA_INSTALLED=1 python3 $WA --decide $wdir/setup.exe)\" = open ] && [ \"\$(SIMPLEOS_WA_INSTALLED=1 python3 $WA --decide $wdir/SETUP2.EXE 2>/dev/null; :)\" = open ]"
mt=$(mktemp -d); mkdir -p "$mt/mime/packages"; cp /usr/share/mime/packages/*.xml "$mt/mime/packages/"
update-mime-database "$mt/mime" >/dev/null 2>&1
check "File types: /vmlinuz or an .efi file is a 'Windows program' in the file manager (SOS Bridge offered, #190)" \
      "env -i XDG_DATA_HOME=/nonexistent XDG_DATA_DIRS=$mt python3 -c \"from gi.repository import Gio; import sys
d = open('$wdir/setup.exe', 'rb').read()
r = {n: Gio.content_type_guess(n, d)[0] for n in ('vmlinuz', 'vmlinuz-6.1.0-28-amd64', 'BOOTX64.EFI', 'setup.exe')}
assert r['vmlinuz'] == r['vmlinuz-6.1.0-28-amd64'] == 'application/x-simpleos-linux-kernel' and r['BOOTX64.EFI'] == 'application/x-simpleos-efi-program' and r['setup.exe'] == 'application/x-ms-dos-executable', r\" 2>/dev/null"
rm -rf "$mt"
check "Windows programs: a catalog key of the native list missing in the Software Center" \
      "python3 -c \"$PYLOAD; import subprocess; a = load('a', '$WA'); keys = {l.split(chr(9))[0] for l in subprocess.run(['/usr/local/bin/simpleos-software-center', '--list'], capture_output=True, text=True).stdout.splitlines()}; missing = {k for _p, _n, k in a.NATIVE} - keys; assert not missing, missing\""
: > "$wdir/HandBrake-1.11.2-x86_64-Win_GUI.exe"; : > "$wdir/anki-26.09.4-windows.msi"
check "Windows programs: HandBrake/Anki installer not pointed to the Simple OS version (#181, #182)" \
      "[ \"\$(SIMPLEOS_WA_INSTALLED=1 python3 $WA --decide $wdir/HandBrake-1.11.2-x86_64-Win_GUI.exe)\" = 'native handbrake' ] &&
       [ \"\$(SIMPLEOS_WA_INSTALLED=1 python3 $WA --decide $wdir/anki-26.09.4-windows.msi)\" = 'native anki' ]"
: > "$wdir/calibre-64bit-8.16.2.msi"; : > "$wdir/GeoGebra-Windows-Installer-6-0-9380-0.exe"; : > "$wdir/FileZilla_3.69.5_win64-setup.exe"
check "Windows programs: Calibre/GeoGebra/FileZilla installer not pointed to the Simple OS version (#185)" \
      "[ \"\$(SIMPLEOS_WA_INSTALLED=1 python3 $WA --decide $wdir/calibre-64bit-8.16.2.msi)\" = 'native calibre' ] &&
       [ \"\$(SIMPLEOS_WA_INSTALLED=1 python3 $WA --decide $wdir/GeoGebra-Windows-Installer-6-0-9380-0.exe)\" = 'native geogebra' ] &&
       [ \"\$(SIMPLEOS_WA_INSTALLED=1 python3 $WA --decide $wdir/FileZilla_3.69.5_win64-setup.exe)\" = 'native filezilla' ]"
# #185: Windows' autostart folder ("Programs\StartUp") is no menu – ShareX was in the menu twice
wsm=$(mktemp -d)
mkdir -p "$wsm/b/bottles/Windows/drive_c/users/u/AppData/Roaming/Microsoft/Windows/Start Menu/Programs/StartUp" \
         "$wsm/b/bottles/Windows/drive_c/ProgramData/Microsoft/Windows/Start Menu/Programs/ShareX"
: > "$wsm/b/bottles/Windows/drive_c/users/u/AppData/Roaming/Microsoft/Windows/Start Menu/Programs/StartUp/ShareX.lnk"
: > "$wsm/b/bottles/Windows/drive_c/ProgramData/Microsoft/Windows/Start Menu/Programs/ShareX/ShareX.lnk"
check "Windows programs: a shortcut in the autostart folder became a second menu entry (#185)" \
      "python3 -c \"$PYLOAD; import pathlib; a = load('a', '$WA'); a.BOTTLES_DATA = pathlib.Path('$wsm/b')
f = a.start_menu_shortcuts(); assert list(f) == ['simpleos-bridge-sharex-sharex.desktop'], f\""
rm -rf "$wsm"
# #184: a program that did not open twice -> its Simple OS version by the menu name, otherwise "What works?"
check "Windows programs: a menu name not matched to its Simple OS version (#184)" \
      "python3 -c \"$PYLOAD; a = load('a', '$WA'); f = a.native_for_program;
assert f('OBS Studio') == ('OBS Studio', 'obs'); assert f('Zoom Workplace') == ('Zoom', 'zoom'); assert f('HandBrake')[1] == 'handbrake'
assert f('Notepad++') is None; assert f('Zoomit') is None; assert f('') is None\""
rm -rf "$wdir"
check "Windows programs: does not start the program in the bottle Windows (no bottle choice)" \
      "SIMPLEOS_WA_INSTALLED=1 SIMPLEOS_WA_DRYRUN=1 python3 $WA $wexe | grep -qx \"DRYRUN: run \$(readlink -f $wexe) in bottle Windows of com.usebottles.bottles\""
check "Windows programs: sandbox gets the home folder for a program lying directly in it" \
      "python3 -c \"$PYLOAD; import pathlib; a = load('a', '$WA'); h = str(pathlib.Path.home()); assert a.sandbox_access(h + '/x.exe') == h + '/x.exe'; assert a.sandbox_access(h + '/Downloads/x.exe') == h + '/Downloads'\""
# the check before installing comes from lib/simpleos/flathub-install (#204): a stand-in prints its reason line
check "Windows programs: too little space in Live mode not explained (flathub-install --check)" \
      "fc=\$(mktemp); printf '#!/bin/sh\necho \"REASON: space 100 2000\"\nexit 1\n' > \$fc; chmod 0755 \$fc;
       python3 -c \"$PYLOAD; a = load('a', '$WA'); a.is_live = lambda: True; a.FLATHUB = '\$fc'; r = a.flathub_check(); t = a.problem_text(r)
assert r == 'space 100 2000' and 'Live mode' in t and '100 MB' in t and '2000 MB' in t, (r, t)
assert a.problem_text('network').startswith('Flathub can') and a.problem_text('') is None\""
rm -f "$wexe"
for t in application/x-ms-dos-executable application/x-msi application/x-msdownload; do
    check "Windows programs: $t does not open SOS Bridge (archive manager?)" \
          "env -i HOME=/nonexistent XDG_DATA_DIRS=/usr/local/share:/usr/share XDG_CONFIG_DIRS=/etc/xdg xdg-mime query default $t | grep -qx simpleos-windows-app.desktop"
done
check "Windows programs: launcher without the .exe/.msi types" \
      "grep -q '^MimeType=application/x-ms-dos-executable;.*application/x-msi;' /usr/share/applications/simpleos-windows-app.desktop && grep -qx 'NoDisplay=true' /usr/share/applications/simpleos-windows-app.desktop"
check "Windows programs: help page missing or not in the Help menu / search" \
      "[ -f /usr/share/simpleos/windows-programs.html ] && grep -q '<title>Windows programs on Simple OS</title>' /usr/share/simpleos/windows-programs.html &&
       grep -q 'simpleos-windows-app --help-page' /etc/skel/.config/openbox/menu.xml && grep -q '^Exec=/usr/local/bin/simpleos-windows-app --help-page' /usr/share/applications/simpleos-windows-help.desktop"
check "Windows programs: help page promises that everything runs" "! grep -qiE 'all windows programs|every windows program' /usr/share/simpleos/windows-programs.html"
check "welcome-viewer: bare page name not looked up in /usr/share/simpleos or no own title" \
      "wv=\$(env -i HOME=$HOME PATH=/usr/bin:/bin LANG=en_US.UTF-8 python3 /usr/local/lib/simpleos/welcome-viewer --probe windows-programs.html 2>/dev/null) &&
       printf '%s\n' \"\$wv\" | grep -qx 'page: /usr/share/simpleos/windows-programs.html' &&
       printf '%s\n' \"\$wv\" | grep -qx 'title: Windows programs on Simple OS' &&
       env -i HOME=$HOME PATH=/usr/bin:/bin LANG=en_US.UTF-8 python3 /usr/local/lib/simpleos/welcome-viewer --probe 2>/dev/null | grep -qx 'title: Welcome to Simple OS'"
check "Thunar: right-click 'Run with SOS Bridge' missing" \
      "grep -q '<command>/usr/local/bin/simpleos-windows-app %f</command>' /etc/skel/.config/Thunar/uca.xml && grep -q '<patterns>\*.exe;\*.EXE;\*.msi;\*.MSI</patterns>' /etc/skel/.config/Thunar/uca.xml"
# progress-filter reads the English lines of flatpak/apt/timeshift: on a German system Flatpak printed "1 wird installiert/3 …"
# and no progress window got a percentage. Every parsed call runs through c_run of i18n.sh (#260: LANGUAGE unset,
# LC_ALL=C.UTF-8; the Flathub installs: lib/simpleos/flathub-install, #204); our own texts stay translated – the root
# helpers pass the language to the Python filters as SIMPLEOS_LANG, no longer as LANGUAGE, which apt reads too. And
# simpleos-progress knows the translated "Done".
check "Progress: a tool whose output progress-filter reads runs in the system language (no percentages in German)" \
      "[ \$(grep -c 'c_run \\(apt-get\\|\\\$APT_GET\\|flatpak\\|timeout 1800 fwupdmgr\\)' /usr/local/sbin/simpleos-system-setup) -eq 4 ] &&
       grep -q 'c_run \$unbuf timeshift' /usr/local/sbin/simpleos-backup-helper &&
       grep -q 'c_run flatpak install' /usr/local/lib/simpleos/flathub-install &&
       python3 -B -c \"import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python'); from simpleos.progress_protocol import State, DONE_WORDS
assert 'Done' in DONE_WORDS and 'Fertig' in DONE_WORDS, DONE_WORDS
st = State('T'); st.feed('STEP: Installieren'); st.feed('STEP: Fertig'); assert st.title == 'Installieren', st.title\""
# #260: the behavior behind it. c_run (also for a shell function: the Wi-Fi tool's nmcli), c_env, and the language of a
# root helper (no LANG: pkexec) – in SIMPLEOS_LANG for our filters, not in LANGUAGE for apt
crl=$(mktemp); printf 'LANG=de_DE.UTF-8\n' > "$crl"
check "c_run: a parsed program gets LANGUAGE or a non-English LC_ALL (apt/nmcli lines in German, #260)" \
      "[ \"\$(env -i PATH=/usr/bin:/bin LANG=de_DE.UTF-8 LANGUAGE=de:en LC_ALL=de_DE.UTF-8 sh -c '. /usr/local/lib/simpleos/i18n.sh
f() { echo \"\${LANGUAGE-unset} \$LC_ALL\"; }; c_run sh -c \"echo \\\"\\\${LANGUAGE-unset} \\\$LC_ALL\\\"\"; c_run f; echo \"\$LANGUAGE \$LC_ALL\"')\" = \"\$(printf 'unset C.UTF-8\nunset C.UTF-8\nde:en de_DE.UTF-8')\" ] &&
       env -i PATH=/usr/bin:/bin LANGUAGE=de LC_ALL=de_DE.UTF-8 python3 -B -c \"import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python')
from simpleos.run import c_env, c_run; e = c_env(); assert e['LC_ALL'] == 'C.UTF-8' and 'LANGUAGE' not in e, e
r = c_run('sh', '-c', 'echo \\\${LANGUAGE-unset} \\\$LC_ALL'); assert r.stdout == 'unset C.UTF-8\n', r\""
check "i18n.sh as root without LANG: the system language not passed as SIMPLEOS_LANG, or exported as LANGUAGE (apt in German, #260)" \
      "[ \"\$(env -i PATH=/usr/bin:/bin SIMPLEOS_LOCALE_FILE=$crl sh -c '. /usr/local/lib/simpleos/i18n.sh; sh -c \"echo \\\${SIMPLEOS_LANG-unset} \\\${LANGUAGE-unset}\"')\" = 'de_DE unset' ] &&
       [ \"\$(env -i PATH=/usr/bin:/bin LANG=fr_FR.UTF-8 SIMPLEOS_LOCALE_FILE=$crl sh -c '. /usr/local/lib/simpleos/i18n.sh; echo \${SIMPLEOS_LANG-unset}')\" = unset ]"
i18n_done() { env -i PATH=/usr/bin:/bin "$@" python3 -B -c "import sys; sys.path.insert(0, '/usr/local/lib/simpleos/python')
from simpleos.i18n import _; print(_('Done'))"; }
check "simpleos.i18n: SIMPLEOS_LANG of a root helper ignored, or it wins over the session's language (#260)" \
      "[ \"\$(i18n_done SIMPLEOS_LANG=de_DE)\" = Fertig ] && [ \"\$(i18n_done SIMPLEOS_LANG=de LC_ALL=C.UTF-8)\" = Fertig ] &&
       [ \"\$(i18n_done SIMPLEOS_LANG=de LANG=en_US.UTF-8)\" = Done ] && [ \"\$(i18n_done LANGUAGE=de SIMPLEOS_LANG=fr)\" = Fertig ] &&
       [ \"\$(i18n_done LANG=C)\" = Done ]"
rm -f "$crl"
# #151: a failed first setup left a half-made bottle "Windows" -> the next try made "Windows__123" and every double-click
# ended in Bottles' bottle picker. Now: half-made bottle removed, one retry, a plain "could not be set up" window.
check "SOS Bridge: a half-made bottle blocks every later try / failure opens Bottles' bottle picker (#151)" \
      "python3 -c \"$PYLOAD; w = load('w', '/usr/local/bin/simpleos-windows-app')
import inspect; src = inspect.getsource(w.create_bottle)
assert w.CREATE_TRIES >= 2 and 'remove_half_made_bottle()' in src
calls = []
w.DRYRUN = False; w.bottle_ready = lambda: False; w.create_bottle = lambda: False
w.respawn = lambda *a: calls.append(a); w.notify = lambda *a, **k: calls.append(('notify',))
w.open_in_bottles_window = lambda p: calls.append(('bottles window', p))
assert w.open_in_bottles('/tmp/setup.exe') is False and calls == [('--setup-failed', '/tmp/setup.exe')], calls\""
# #153: Windows programs started from the menu saw none of the person's folders (Bottles' sandbox, the bottle's own
# Documents/Downloads … in ~/.var/app); shortcuts directly in "Start Menu" (SumatraPDF) got no menu entry; repair and
# variant shortcuts (VLC reset/skinned, LibreOffice troubleshoot mode) cluttered the menu.
wa153=$(mktemp -d)
cat > "$wa153/t.py" <<'PY'
import importlib.machinery as m, importlib.util as u, os, sys
from pathlib import Path
h = Path(sys.argv[1])
ld = m.SourceFileLoader("w", "/usr/local/bin/simpleos-windows-app")
w = u.module_from_spec(u.spec_from_loader("w", ld)); ld.exec_module(w)
real = {n: h / n for n in ("Documents", "Downloads", "Pictures", "Music", "Videos", "Desktop")}
assert {r for _w, r, _p in w.user_folders()} == {str(p) for p in real.values()}, w.user_folders()
cli = w.bottles_cli("run", "-b", "Windows")
assert all(f"--filesystem={p}" in cli for p in ("xdg-documents", "xdg-download", "xdg-desktop")) and "--filesystem=home" not in cli, cli
prof = w.BOTTLES_DATA / "bottles/Windows/drive_c/users/t"
for n in ("Documents/Music", "Documents/Templates", "Pictures/Screenshots", "Downloads", "Desktop"):
    (prof / n).mkdir(parents=True, exist_ok=True)
(prof / "Documents/brief.txt").write_text("new")
(real["Documents"] / "brief.txt").write_text("old")
w.link_user_folders(); w.link_user_folders()
for n in ("Documents", "Downloads", "Pictures", "Music", "Videos"):
    assert os.readlink(prof / n) == str(real[n]), n
assert not (prof / "Desktop").is_symlink()
assert (real["Documents"] / "brief.txt").read_text() == "old" and (real["Documents"] / "brief (2).txt").read_text() == "new"
assert not (real["Documents"] / "Music").exists() and not (real["Pictures"] / "Screenshots").exists()
menu = w.BOTTLES_DATA / "bottles/Windows/drive_c/users/t/AppData/Roaming/Microsoft/Windows/Start Menu"
for n in ("SumatraPDF.lnk", "Programs/VideoLAN/VLC media player.lnk", "Programs/VideoLAN/VLC media player skinned.lnk",
          "Programs/VideoLAN/VLC media player - reset preferences and cache files.lnk",
          "Programs/LibreOffice/LibreOffice (Troubleshoot Mode).lnk", "Programs/LibreOffice/LibreOffice Writer.lnk"):
    (menu / n).parent.mkdir(parents=True, exist_ok=True); (menu / n).write_text("lnk")
names = sorted(v[0] for v in w.start_menu_shortcuts().values())
assert names == ["LibreOffice Writer", "SumatraPDF", "VLC media player"], names
PY
mkdir -p "$wa153/h/.config" && for n in Documents Downloads Pictures Music Videos Desktop; do mkdir -p "$wa153/h/$n"; done
printf 'XDG_%s_DIR="$HOME/%s"\n' DOCUMENTS Documents DOWNLOAD Downloads PICTURES Pictures MUSIC Music VIDEOS Videos DESKTOP Desktop > "$wa153/h/.config/user-dirs.dirs"
check "SOS Bridge: Windows programs don't get the person's folders / Start Menu shortcuts missed / repair entries in the menu (#153)" \
      "env -i PATH=/usr/bin:/bin HOME=$wa153/h USER=t XDG_CONFIG_HOME=$wa153/h/.config XDG_CACHE_HOME=$wa153/h/.cache python3 $wa153/t.py $wa153/h"
rm -rf "$wa153"
# #244: ":" in a folder name cut the sandbox grant; a shortcut name with a line break could add an Exec= line; a bottle
# in use without bottle.yml was deleted; the log had no limit; any process with ".exe" in its arguments counted as the
# opened program
wa244=$(mktemp -d)
cat > "$wa244/t.py" <<'PY'
import importlib.machinery as m, importlib.util as u, os, sys
from pathlib import Path
h = Path(sys.argv[1])
ld = m.SourceFileLoader("w", "/usr/local/bin/simpleos-windows-app")
w = u.module_from_spec(u.spec_from_loader("w", ld)); ld.exec_module(w)
assert w.filesystem_arg("/home/t/Downloads/Game: Deluxe") == "--filesystem=/home/t/Downloads/Game\\: Deluxe"
assert w.filesystem_arg("/home/t/a\\b") == "--filesystem=/home/t/a\\\\b"
menu = w.BOTTLES_DATA / "bottles/Windows/drive_c/ProgramData/Microsoft/Windows/Start Menu/Programs"
menu.mkdir(parents=True)
(menu / "Good.lnk").write_text("lnk"); (menu / "Bad\nExec=evil.lnk").write_text("lnk")
assert [v[0] for v in w.start_menu_shortcuts().values()] == ["Good"], w.start_menu_shortcuts()
bottle = w.BOTTLES_DATA / "bottles/Windows"
assert w.remove_half_made_bottle() is False and bottle.is_dir()              # shortcuts = programs: kept
(menu / "Good.lnk").unlink(); (menu / "Bad\nExec=evil.lnk").unlink()
pf = bottle / "drive_c/Program Files"
(pf / "Common Files").mkdir(parents=True); (pf / "Notepad++").mkdir()
assert w.remove_half_made_bottle() is False and bottle.is_dir()              # a program folder: kept
(pf / "Notepad++").rmdir()
(bottle / "drive_c/windows").mkdir(); (bottle / "drive_c/windows/win.ini").write_text("x")
(bottle / "drive_c/users/t/AppData/Roaming/Microsoft").mkdir(parents=True)
(bottle / "drive_c/users/t/AppData/Roaming/Microsoft/x.dat").write_text("x")
(bottle / "drive_c/users/t/Saved Games").mkdir()
kept = w.BOTTLES_DATA / "kept"
assert w.remove_half_made_bottle() is True and not bottle.exists() and not kept.exists()    # only Wine's own: removed (#151)
# a program without an installer (no Program Files, no shortcut) and its saves: out of the way, but not deleted
for part in ("Games/Old/save.dat", "users/t/AppData/Roaming/Tool/settings.ini", "users/t/Saved Games/Foo/1.sav"):
    f = bottle / "drive_c" / part; f.parent.mkdir(parents=True); f.write_text("mine")
    assert w.remove_half_made_bottle() is True and not bottle.exists(), part
    assert [p.read_text() for p in kept.glob("*/drive_c/" + part)] == ["mine"], (part, list(kept.rglob("*")))
assert w.in_bottles(os.getpid()) is False and w.in_bottles(999999999) is True
log = w.LOG; log.parent.mkdir(parents=True, exist_ok=True)
log.write_bytes(b"x" * 100 + b"\n" + b"line\n" * 600000)
w.log("one more")
data = log.read_bytes()
assert len(data) < w._log.TAIL + 100 and data.startswith(b"[older lines removed]\nline\n") and data.endswith(b"one more\n"), len(data)
PY
mkdir -p "$wa244/h"
check "SOS Bridge: ':' in a folder, a line break in a shortcut name, a bottle in use without bottle.yml, the log size or other '.exe' processes (#244)" \
      "env -i PATH=/usr/bin:/bin HOME=$wa244/h USER=t XDG_CACHE_HOME=$wa244/h/.cache python3 $wa244/t.py $wa244/h"
rm -rf "$wa244"
# #154/#156/#165: Bottles made an empty ~/Games/umu; the menu said "Bottles", not "SOS Bridge"; the Windows programs'
# entries stayed in the menu after SOS Bridge was removed and did nothing when clicked.
check "SOS Bridge: Bottles may still create ~/Games/umu (#154)" \
      "grep -qx 'filesystems=!~/Games/umu;' /var/lib/flatpak/overrides/com.usebottles.bottles && [ -x /usr/share/simpleos/edition/migrations/system/120-bottles-games ]"
check "SOS Bridge: the menu entries are not updated at sign-in (#156)" \
      "grep -qx 'Exec=/usr/local/bin/simpleos-windows-app --sync-menu' /etc/xdg/autostart/simpleos-windows-app.desktop"
wa156=$(mktemp -d)
cat > "$wa156/t.py" <<'PY'
import importlib.machinery as m, importlib.util as u, os, sys
from pathlib import Path
h = Path(sys.argv[1])
ld = m.SourceFileLoader("w", "/usr/local/bin/simpleos-windows-app")
w = u.module_from_spec(u.spec_from_loader("w", ld)); ld.exec_module(w)
exports = Path(os.environ["SIMPLEOS_WA_EXPORTS"])
(exports / "com.usebottles.bottles.desktop").write_text(
    "[Desktop Entry]\nName=Bottles\nName[de]=Bottles\nKeywords=wine;\nKeywords[de]=wine;\n"
    "Exec=/usr/bin/flatpak run --branch=stable --command=bottles com.usebottles.bottles %u\nIcon=com.usebottles.bottles\n"
    "[Desktop Action new]\nName=New bottle\n")
lnk = w.BOTTLES_DATA / "bottles/Windows/drive_c/ProgramData/Microsoft/Windows/Start Menu/Programs/7-Zip/7-Zip File Manager.lnk"
lnk.parent.mkdir(parents=True); lnk.write_text("lnk")
(h / "Games/umu").mkdir(parents=True)
w.sync_menu()
launcher = (w.MENU_DIR / "com.usebottles.bottles.desktop").read_text()
assert "Name=SOS Bridge\n" in launcher and "Name[de]" not in launcher and "Keywords[de]" not in launcher, launcher
assert f"TryExec={w.BOTTLES_BIN}" in launcher and "Exec=/usr/bin/flatpak run" in launcher and "Name=New bottle" in launcher
entry = (w.MENU_DIR / "simpleos-bridge-7-zip-7-zip-file-manager.desktop").read_text()
assert f"TryExec={w.BOTTLES_BIN}\n" in entry, entry
assert not (h / "Games").exists()
(h / "Games/umu").mkdir(parents=True); (h / "Games/mine").mkdir()
w.sync_menu()
assert not (h / "Games/umu").exists() and (h / "Games/mine").is_dir()
(exports / "com.usebottles.bottles.desktop").unlink()
w.sync_menu()
assert not (w.MENU_DIR / "com.usebottles.bottles.desktop").exists()
assert (w.MENU_DIR / "simpleos-bridge-7-zip-7-zip-file-manager.desktop").is_file()
PY
mkdir -p "$wa156/h" "$wa156/exports"
check "SOS Bridge: launcher not named SOS Bridge / program entries without TryExec / empty ~/Games/umu kept (#154 #156 #165)" \
      "env -i PATH=/usr/bin:/bin HOME=$wa156/h USER=t XDG_CACHE_HOME=$wa156/h/.cache SIMPLEOS_WA_EXPORTS=$wa156/exports python3 $wa156/t.py $wa156/h"
rm -rf "$wa156"
# #261: while a Windows program runs, the menu entries are made again only when a start menu folder changed (it was
# the whole sync_menu() every 15 s for up to 3 hours); one try_until() for the waits
wa261=$(mktemp -d); mkdir -p "$wa261/h"
cat > "$wa261/t.py" <<'PY'
import importlib.machinery as m, importlib.util as u, subprocess, sys
ld = m.SourceFileLoader("w", "/usr/local/bin/simpleos-windows-app")
w = u.module_from_spec(u.spec_from_loader("w", ld)); ld.exec_module(w)
calls = []
assert w.try_until(lambda: calls.append(1) or len(calls) >= 3, 5, 0) is True and len(calls) == 3
calls.clear()
assert not w.try_until(lambda: calls.append(1), 2, 0) and len(calls) == 2
menu = w.BOTTLES_DATA / "bottles/Windows/drive_c/ProgramData/Microsoft/Windows/Start Menu/Programs/7-Zip"
menu.mkdir(parents=True)
(menu / "7-Zip File Manager.lnk").write_text("lnk")
a = w.menu_stamp()
assert a and a == w.menu_stamp()
(menu / "7-Zip File Manager.lnk").write_text("lnk2")
assert a == w.menu_stamp(), "the content of a shortcut is not read"
syncs, polls = [], []
w.sync_menu = lambda: syncs.append(1)
w.link_user_folders = lambda: None
w.time.sleep = lambda s: None
def fake_run(args, **kw):
    if args[0] == "pgrep":
        polls.append(1)
        if len(polls) == 3:
            (menu / "Help.lnk").write_text("lnk")     # the installer adds a shortcut while it runs
        return subprocess.CompletedProcess(args, 0 if len(polls) < 6 else 1)
    return subprocess.CompletedProcess(args, 0)
w.subprocess.run = fake_run
w.run_and_watch(["bottles-cli", "run"])
assert len(polls) == 6 and len(syncs) == 3, (polls, syncs)   # the start, the one change, the end
PY
check "SOS Bridge: the menu entries made again every 15 s while a program runs / try_until() wrong (#261)" \
      "env -i PATH=/usr/bin:/bin HOME=$wa261/h USER=t XDG_CACHE_HOME=$wa261/h/.cache SIMPLEOS_WA_EXPORTS=$wa261/h python3 $wa261/t.py"
rm -rf "$wa261"
check "SOS Bridge: a program entry clicked without SOS Bridge does nothing / no second try (#165)" \
      "python3 -c \"$PYLOAD; import inspect; w = load('w', '/usr/local/bin/simpleos-windows-app')
s = inspect.getsource(w.start_shortcut); r = inspect.getsource(w.run_and_watch)
assert 'bottles_installed()' in s.split('isfile')[0] and 'ask(lnk, start=True)' in s and 'retry=' in s and 'for attempt in (1, 2)' in r
assert 'start.exe' in w.WINE_SERVICES and 'services.exe' in w.WINE_SERVICES\""
for home in /etc/skel /home/simple; do
    check "office marker missing in the menu in $home" "grep -q '<!-- simpleos-office:' '$home/.config/openbox/menu.xml'"
done
