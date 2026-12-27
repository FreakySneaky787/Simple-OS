new_sandbox; helper_mocks   # this part's own $wt and dummies (01-sandbox.sh, #222)
# ---- Task Manager (simpleos-taskmanager): SIGTERM -> SIGKILL after 1.5 s, other users' processes via the pkexec helper,
#      protection against reused PIDs; the GUI self-test (one click, the list follows) runs below with Broadway
TM=/usr/local/bin/simpleos-taskmanager
TMH=/usr/local/sbin/simpleos-taskmanager-helper
check "simpleos-taskmanager: Python syntax error" "$PYSYNTAX $TM"
# (start time in a 64-bit column, overflow after ~248 days of uptime: the GUI self-test in part 45 stores one)
cat > "$wt/tmtest.py" <<'TMTEST'
import importlib.machinery, importlib.util, signal, subprocess, sys, time
ld = importlib.machinery.SourceFileLoader("tm", sys.argv[1])
tm = importlib.util.module_from_spec(importlib.util.spec_from_loader("tm", ld)); ld.exec_module(tm)
def start(p):
    time.sleep(0.2)
    return tm.read_stat(p.pid)[3]
# 1. reacts to SIGTERM -> "terminated", fast, on_signal right away
p = subprocess.Popen(["sleep", "60"]); st = start(p); calls = []
t = time.monotonic(); r = tm.end_process(p.pid, st, on_signal=lambda: calls.append(time.monotonic() - t)); p.wait()
assert r == "terminated" and time.monotonic() - t < 1.0 and calls and calls[0] < 0.2, (r, calls)
# 2. ignores SIGTERM -> after ~1.5 s automatically SIGKILL -> "killed"
p = subprocess.Popen(["sh", "-c", "trap '' TERM; while :; do sleep 0.2; done"]); st = start(p)
t = time.monotonic(); r = tm.end_process(p.pid, st); el = time.monotonic() - t; p.wait()
assert r == "killed" and 1.4 <= el <= 3.5, (r, el)
# 3. PID reused (different start time) -> no signal
sent = []
p = subprocess.Popen(["sleep", "60"]); st = start(p)
r = tm.end_process(p.pid, st + 1, kill=lambda pid, sig: sent.append(sig))
assert r == "gone" and not sent, (r, sent); p.kill(); p.wait()
# 4. another user's process (PermissionError) -> pkexec + helper with PID and start time, result taken over
p = subprocess.Popen(["sleep", "60"]); st = start(p)
def deny(pid, sig): raise PermissionError
for rc, out, want in ((0, "killed\n", "killed"), (0, "terminated\n", "terminated"), (126, "", "denied"),
                      (3, "", "gone"), (1, "", "failed")):
    seen = []
    def runner(cmd, **kw):
        seen.append(cmd); return subprocess.CompletedProcess(cmd, rc, out, "")
    r = tm.end_process(p.pid, st, kill=deny, runner=runner)
    assert r == want and seen == [["pkexec", tm.HELPER, "--end", str(p.pid), str(st)]], (rc, r, seen)
p.kill(); p.wait()
# 5. list: no kernel threads/zombies, own process included
names = {x["pid"] for x in tm.processes()}
import os
assert os.getpid() in names, "own process missing"
# 6. #217: what stays the same while a process lives is read once – but an exec (same PID and start time) gives the
# new name; the user's name is looked up once
opened, real_open = [], open
def counting(path, *a, **k):
    opened.append(str(path)); return real_open(path, *a, **k)
tm.open = counting
p = subprocess.Popen(["sh", "-c", "sleep 0.5; exec sleep 60"]); time.sleep(0.2)
tm._known.clear(); first = {x["pid"]: x["name"] for x in tm.processes()}
n_first = sum(x.endswith("/cmdline") for x in opened); opened.clear()
second = {x["pid"]: x["name"] for x in tm.processes()}
n_second = sum(x.endswith("/cmdline") for x in opened)
assert first[os.getpid()] == second[os.getpid()] and first[p.pid] == second[p.pid] == "sh", (first.get(p.pid), second.get(p.pid))
assert n_first >= 2 and n_second < n_first and n_second <= 2, (n_first, n_second)
time.sleep(0.8)
assert {x["pid"]: x["name"] for x in tm.processes()}[p.pid] == "sleep", "the name after exec"
p.kill(); p.wait()
# a process that changes its owner while it lives (sudo, a service that gives up root) is shown as the new one's
if os.geteuid() == 0:
    p = subprocess.Popen(["python3", "-c", "import os, time; time.sleep(0.6); os.setuid(65534); time.sleep(60)"]); time.sleep(0.2)
    uid = lambda: {x["pid"]: x["uid"] for x in tm.processes(all_users=True)}[p.pid]
    before = uid(); time.sleep(0.9); after = uid()
    p.kill(); p.wait()
    assert (before, after) == (0, 65534), (before, after)
looked = []
def fake_getpwuid(uid):
    looked.append(uid)
    return type("P", (), {"pw_name": f"u{uid}"})()
tm.pwd.getpwuid = fake_getpwuid
tm._users.clear(); tm.processes(); tm.processes()
assert looked and len(looked) == len(set(looked)), looked
TMTEST
check "simpleos-taskmanager: ending (SIGTERM, SIGKILL after 1.5 s, PID protection, pkexec) wrong" "python3 $wt/tmtest.py $TM"
rm -f "$wt/tmtest.py"
# Root helper (the hook runs as root): real test processes
check "Task Manager helper: SIGTERM process not ended" \
      "sleep 60 & p=\$!; /bin/sleep 0.2; st=\$(cut -d' ' -f22 /proc/\$p/stat); out=\$($TMH --end \$p \$st); rc=\$?; wait \$p 2>/dev/null; [ \$rc -eq 0 ] && [ \"\$out\" = terminated ]"
check "Task Manager helper: SIGTERM ignorer not ended via SIGKILL" \
      "sh -c 'trap \"\" TERM; while :; do sleep 0.2; done' & p=\$!; /bin/sleep 0.3; st=\$(cut -d' ' -f22 /proc/\$p/stat);
       out=\$($TMH --end \$p \$st); rc=\$?; wait \$p 2>/dev/null; [ \$rc -eq 0 ] && [ \"\$out\" = killed ]"
check "Task Manager helper: reused PID (wrong start time) ended anyway" \
      "sleep 60 & p=\$!; /bin/sleep 0.2; $TMH --end \$p 1 >/dev/null 2>&1; rc=\$?; alive=0; kill -0 \$p 2>/dev/null && alive=1; kill \$p; wait \$p 2>/dev/null; [ \$rc -eq 3 ] && [ \$alive -eq 1 ]"
check "Task Manager helper: PID 1 / invalid arguments not rejected" \
      "$TMH --end 1 1 >/dev/null 2>&1; a=\$?; $TMH --end '1;id' 1 >/dev/null 2>&1; b=\$?; $TMH --end 5 >/dev/null 2>&1; c=\$?; [ \$a -eq 2 ] && [ \$b -eq 2 ] && [ \$c -eq 2 ]"
if [ "$(cat /proc/2/comm 2>/dev/null)" = kthreadd ]; then
    check "Task Manager helper: kernel thread not rejected" "$TMH --end 2 \$(cut -d' ' -f22 /proc/2/stat) >/dev/null 2>&1; [ \$? -eq 2 ]"
fi
check "Task Manager: polkit action for the helper missing (password)" \
      "python3 -c 'import sys, xml.etree.ElementTree as E
a = {x.get(\"id\"): x for x in E.parse(sys.argv[1]).getroot().findall(\"action\")}[\"org.simpleos.taskmanager\"]
assert a.find(\"annotate\").text == \"/usr/local/sbin/simpleos-taskmanager-helper\" and a.find(\"defaults\").findtext(\"allow_active\") == \"auth_admin_keep\"' /usr/share/polkit-1/actions/org.simpleos.power-tools.policy"
check "Task Manager: lxtask still wired up or launcher missing" \
      "! grep -rqs 'lxtask' /etc/skel/.config/openbox /usr/local/bin/simpleos-control-center $CCUI &&
       grep -qx 'Exec=/usr/local/bin/simpleos-taskmanager' /usr/share/applications/simpleos-taskmanager.desktop"

# ---- Drivers & Hardware (simpleos-drivers): detection as a pure function with typical devices
DRV=/usr/local/bin/simpleos-drivers
check "simpleos-drivers: Python syntax error" "$PYSYNTAX $DRV"
cat > "$wt/drvtest.py" <<'DRVTEST'
import importlib.machinery, importlib.util, re, sys
ld = importlib.machinery.SourceFileLoader("d", sys.argv[1])
d = importlib.util.module_from_spec(importlib.util.spec_from_loader("d", ld)); ld.exec_module(d)
def pci(*devs):
    out = []
    for slot, cls, cid, name, ven, dev, drv in devs:
        out.append(f"{slot} {cls} [{cid}]: {name} [{ven}:{dev}] (rev 01)")
        if drv:
            out.append(f"\tKernel driver in use: {drv}")
    return "\n".join(out)
INTEL_CPU = "Vendor ID:  GenuineIntel\nModel name: 12th Gen Intel(R) Core(TM) i7-1260P\n"
AMD_CPU = "Vendor ID:  AuthenticAMD\nModel name: AMD Ryzen 7 5800U\n"
FW = "i915/adlp_dmc.bin\ni915/adlp_guc_70.bin\ni915/tgl_guc_70.bin"
def run(lspci="", lsusb="", lscpu=INTEL_CPU, installed="", virt="none", wireless="", secureboot="", firmware=FW,
        kernel="6.12.122+deb13-amd64"):
    return d.scan({"lspci": lspci, "lsusb": lsusb, "lscpu": lscpu, "installed": installed, "virt": virt,
                   "wireless": wireless, "secureboot": secureboot, "firmware": firmware, "kernel": kernel})
BASE = "firmware-linux-nonfree firmware-misc-nonfree firmware-realtek firmware-iwlwifi firmware-atheros"
# Hybrid laptop: Intel + NVIDIA Ampere (nouveau), Broadcom BCM4360 without a driver, Intel CPU without microcode, Secure Boot
r = run(pci(("00:02.0", "VGA compatible controller", "0300", "Intel Corporation Alder Lake-P GT2 [Iris Xe Graphics]", "8086", "46a6", "i915"),
            ("01:00.0", "3D controller", "0302", "NVIDIA Corporation GA107M [GeForce RTX 3050 Mobile]", "10de", "25a2", "nouveau"),
            ("02:00.0", "Network controller", "0280", "Broadcom Inc. and subsidiaries BCM4360 802.11ac Wireless Network Adapter", "14e4", "43a0", "")),
        installed=BASE, secureboot="1")
# #248: with Secure Boot on the NVIDIA driver is not recommended (the kernel would refuse the module), the card says why
assert r["recommended"] == ["broadcom-sta-dkms", "linux-headers-amd64", "intel-microcode"], r["recommended"]
assert r["gpu"][0]["name"] == "Intel Iris Xe Graphics (Alder Lake)" and r["gpu"][0]["status"] == "Working (i915)", r["gpu"][0]
assert "Secure Boot" in r["gpu"][1]["status"] and r["gpu"][1]["packages"] == [], r["gpu"][1]
assert r["wifi"][0]["status"] == "Driver missing" and any("Secure Boot" in n for n in r["notes"]), r
# the same laptop with Secure Boot off -> the NVIDIA driver is recommended
r = run(pci(("01:00.0", "3D controller", "0302", "NVIDIA Corporation GA107M [GeForce RTX 3050 Mobile]", "10de", "25a2", "nouveau")),
        installed=BASE + " intel-microcode")
assert r["recommended"] == ["nvidia-driver", "linux-headers-amd64"] and not r["notes"], r
# Kepler (GTX 770): Debian 13 has no driver for it any more (470 is gone) -> stays with nouveau and says so. With Secure
# Boot on too: turning it off would not help, so it must not be named
for sb in ("", "1"):
    r = run(pci(("01:00.0", "VGA compatible controller", "0300", "NVIDIA Corporation GK104 [GeForce GTX 770]", "10de", "1184", "nouveau")),
            installed=BASE + " intel-microcode", secureboot=sb)
    assert r["recommended"] == [] and r["gpu"][0]["packages"] == [] and "Debian 13" in r["gpu"][0]["status"], r
    assert "Secure Boot" not in r["gpu"][0]["status"] and not r["notes"], r
# NVIDIA driver installed but not loaded with Secure Boot on -> the note
r = run(pci(("01:00.0", "3D controller", "0302", "NVIDIA Corporation GA107M [GeForce RTX 3050 Mobile]", "10de", "25a2", "nouveau")),
        installed=BASE + " intel-microcode nvidia-driver linux-headers-amd64", secureboot="1")
assert r["recommended"] == [] and r["gpu"][0]["status"].startswith("NVIDIA driver installed") and \
    any(n.startswith("Secure Boot is on: the NVIDIA driver only works") for n in r["notes"]), r
# Fermi (GTX 580) -> stays with nouveau; NVIDIA driver active -> nothing
r = run(pci(("01:00.0", "VGA compatible controller", "0300", "NVIDIA Corporation GF110 [GeForce GTX 580]", "10de", "1080", "nouveau")), installed=BASE + " intel-microcode")
assert r["recommended"] == [] and "nouveau" in r["gpu"][0]["status"], r
r = run(pci(("01:00.0", "VGA compatible controller", "0300", "NVIDIA Corporation AD104 [GeForce RTX 4070]", "10de", "2786", "nvidia")), installed=BASE + " intel-microcode")
assert r["recommended"] == [] and r["gpu"][0]["status"] == "NVIDIA driver active", r
# RTX 50 (Blackwell, ID >= 0x2900): Debian 13's driver 550 does not know it -> nothing recommended, honest status + note
for dev_id, gpu in (("2b85", "GB202 [GeForce RTX 5090]"), ("2d04", "GB206 [GeForce RTX 5060 Ti]")):
    r = run(pci(("01:00.0", "VGA compatible controller", "0300", "NVIDIA Corporation " + gpu, "10de", dev_id, "nouveau")), installed=BASE + " intel-microcode")
    assert r["recommended"] == [] and r["gpu"][0]["status"].startswith("Too new") and "Debian 13" in r["notes"][0], r
# Virtual machine: virtio graphics, AMD CPU -> nothing recommended, the host takes care of microcode
r = run(pci(("00:01.0", "VGA compatible controller", "0300", "Red Hat, Inc. Virtio 1.0 GPU", "1af4", "1050", "virtio-pci")), lscpu=AMD_CPU, virt="kvm")
assert r["recommended"] == [] and "host" in r["cpu"]["status"] and "Virtual" in r["gpu"][0]["status"], r
# Wi-Fi: Intel bound + interface -> working; Intel bound without an interface and without firmware -> firmware-iwlwifi
W = ("00:14.3", "Network controller", "0280", "Intel Corporation Wi-Fi 6 AX201", "8086", "a0f0", "iwlwifi")
r = run(pci(W), installed=BASE + " intel-microcode", wireless="wlan0 iwlwifi")
assert r["recommended"] == [] and r["wifi"][0]["status"] == "Working (wlan0)", r["wifi"]
r = run(pci(W), installed="firmware-linux-nonfree intel-microcode")
assert r["recommended"] == ["firmware-iwlwifi"], r["recommended"]
# MediaTek and Ralink: their firmware is in firmware-mediatek since 2025, not in firmware-misc-nonfree any more
for ven, dev, name in (("14c3", "7961", "MEDIATEK Corp. MT7921 802.11ax"), ("1814", "3290", "Ralink corp. RT3290 Wireless")):
    r = run(pci(("02:00.0", "Network controller", "0280", name, ven, dev, "")), installed="firmware-linux-nonfree firmware-misc-nonfree intel-microcode")
    assert r["recommended"] == ["firmware-mediatek"], (name, r["recommended"])
r = run(lsusb="Bus 001 Device 003: ID 148f:5370 Ralink Technology, Corp. RT5370 Wireless Adapter\n", installed="firmware-linux-nonfree firmware-misc-nonfree intel-microcode")
assert r["recommended"] == ["firmware-mediatek"], r["recommended"]
# USB: Realtek Wi-Fi stick without an interface -> firmware-realtek; a wireless mouse is not Wi-Fi
r = run(lsusb="Bus 001 Device 003: ID 0bda:8179 Realtek Semiconductor Corp. RTL8188EUS 802.11n Wireless Network Adapter\n"
              "Bus 001 Device 004: ID 145f:01d6 Trust Trust Wireless Mouse\n", installed="firmware-linux-nonfree intel-microcode")
assert r["recommended"] == ["firmware-realtek"] and len(r["wifi"]) == 1, r
# AMD graphics without firmware, AMD CPU without microcode
r = run(pci(("05:00.0", "VGA compatible controller", "0300", "Advanced Micro Devices, Inc. [AMD/ATI] Navi 23 [Radeon RX 6600/6600 XT/6600M]", "1002", "73ff", "amdgpu")), lscpu=AMD_CPU, installed=BASE)
assert r["recommended"] == ["firmware-amd-graphics", "amd64-microcode"] and r["gpu"][0]["name"] == "AMD Radeon RX 6600/6600 XT/6600M", r
# Intel Core 5 210H (Raptor Lake 0xA7AA): with kernel 6.1 no driver (800x600) -> recommend the current kernel,
# although the metapackage is installed; with 6.12 bound, but firmware missing -> firmware-intel-graphics
RPL_UNBOUND = pci(("00:02.0", "VGA compatible controller", "0300", "Intel Corporation Device", "8086", "a7aa", ""))
RPL = pci(("00:02.0", "VGA compatible controller", "0300", "Intel Corporation Raptor Lake-P [Intel Graphics]", "8086", "a7aa", "i915"))
I = BASE + " intel-microcode linux-image-amd64"
r = run(RPL_UNBOUND, installed=I, kernel="6.1.0-53-amd64")
assert r["recommended"] == ["linux-image-amd64"] and "low resolution" in r["gpu"][0]["status"] and "Raptor Lake" in r["gpu"][0]["name"], r
r = run(RPL_UNBOUND, installed=I, kernel="6.12.122+deb13-amd64")
assert r["recommended"] == [] and "low resolution" in r["gpu"][0]["status"], r
r = run(RPL, installed=I, firmware="")
assert r["recommended"] == ["firmware-intel-graphics"] and r["gpu"][0]["status"].startswith("Firmware missing"), r
r = run(RPL, installed="firmware-linux-nonfree intel-microcode linux-image-amd64", firmware="i915/adlp_dmc.bin")
assert r["recommended"] == ["firmware-misc-nonfree", "firmware-intel-graphics"], r["recommended"]
r = run(RPL, installed=I)
assert r["recommended"] == [] and r["gpu"][0]["status"] == "Working (i915)", r
assert not d.kernel_older("6.12.122+deb13-amd64", (6, 12)) and d.kernel_older("6.1.0-53-amd64", (6, 12)) and not d.kernel_older("", (6, 12))
# the same package list as the root helper (simpleos-system-setup --drivers)
setup = open("/usr/local/sbin/simpleos-system-setup").read()
listed = set(re.search(r'DRIVER_PACKAGES="([^"]*)"', setup).group(1).split())
assert listed == d.ALLOWED, (listed ^ d.ALLOWED)
assert set(d.WIFI_FIRMWARE.values()) | set(d.USB_WIFI_FIRMWARE.values()) <= d.ALLOWED
DRVTEST
check "simpleos-drivers: detection wrong (NVIDIA/Kepler/Fermi, Broadcom, Intel/AMD microcode, USB Wi-Fi, VM)" "python3 $wt/drvtest.py $DRV"
rm -f "$wt/drvtest.py"
dh=$wt/hw; mkdir -p "$dh"
printf '01:00.0 VGA compatible controller [0300]: NVIDIA Corporation TU106 [GeForce RTX 2060] [10de:1f08] (rev a1)\n\tKernel driver in use: nouveau\n' > "$dh/lspci.txt"
printf 'Vendor ID: GenuineIntel\nModel name: Test CPU\n' > "$dh/lscpu.txt"; printf 'firmware-linux-nonfree\nfirmware-misc-nonfree\n' > "$dh/installed.txt"
echo none > "$dh/virt.txt"; : > "$dh/lsusb.txt"; : > "$dh/wireless.txt"; : > "$dh/secureboot.txt"
check "simpleos-drivers --json/--summary wrong" \
      "SIMPLEOS_HW_ROOT=$dh $DRV --json | python3 -c 'import json, sys; r = json.load(sys.stdin); assert r[\"recommended\"] == [\"nvidia-driver\", \"linux-headers-amd64\", \"intel-microcode\"], r' &&
       SIMPLEOS_HW_ROOT=$dh $DRV --summary | grep -qx 'Recommended: nvidia-driver linux-headers-amd64 intel-microcode'"
rm -rf "${dh:?}"
# (only meaningful with downloaded package lists)
if ls /var/lib/apt/lists/*_Packages >/dev/null 2>&1; then
    check "simpleos-drivers: offers a package Debian does not have (the installation would fail)" \
          "python3 -B -c 'import importlib.machinery as m, importlib.util as u, sys; l = m.SourceFileLoader(\"d\", sys.argv[1]); d = u.module_from_spec(u.spec_from_loader(\"d\", l)); l.exec_module(d); print(*sorted(d.ALLOWED), sep=\"\\n\")' $DRV > $VERIFY_TMP/allowed &&
           [ -s $VERIFY_TMP/allowed ] && for p in \$(cat $VERIFY_TMP/allowed); do apt-cache policy \$p | grep -q '^  Candidate: [0-9]' || { echo \"no candidate: \$p\" >&2; false; break; }; done"
fi
check "Driver installation: allowed packages not passed to apt (progress, sources)" \
      "out=\$(SIMPLEOS_SETUP_DRYRUN=1 $SSU --drivers nvidia-driver intel-microcode 2>&1) &&
       printf '%s\n' \"\$out\" | grep -q 'apt-get .*-o APT::Status-Fd=3 install nvidia-driver intel-microcode' &&
       printf '%s\n' \"\$out\" | grep -qx 'PROGRESS: 100' && printf '%s\n' \"\$out\" | grep -qx 'STEP: Done'"
check "Driver installation: foreign package / combination accepted" \
      "SIMPLEOS_SETUP_DRYRUN=1 $SSU --drivers intel-microcode sudo >/dev/null 2>&1; a=\$?;
       SIMPLEOS_SETUP_DRYRUN=1 $SSU --drivers 'nvidia-driver;id' >/dev/null 2>&1; b=\$?;
       SIMPLEOS_SETUP_DRYRUN=1 $SSU --gaming --drivers intel-microcode >/dev/null 2>&1; c=\$?; [ \$a -eq 2 ] && [ \$b -eq 2 ] && [ \$c -eq 2 ]"
check "Drivers: launcher missing" "grep -qx 'Exec=/usr/local/bin/simpleos-drivers' /usr/share/applications/simpleos-drivers.desktop"

# ---- Laptop: touchpad (tap = click, natural scrolling only for the touchpad), lid = sleep
INP=/etc/X11/xorg.conf.d/40-simpleos-input.conf
check "Touchpad: tapping/natural scrolling not on" \
      "awk '/^Section \"InputClass\"/{s=\"\"} /MatchIsTouchpad \"on\"/{s=\"tp\"} s==\"tp\"' $INP | grep -qx '    Option \"Tapping\" \"on\"' &&
       awk '/^Section \"InputClass\"/{s=\"\"} /MatchIsTouchpad \"on\"/{s=\"tp\"} s==\"tp\"' $INP | grep -qx '    Option \"NaturalScrolling\" \"true\"'"
check "Mouse: natural scrolling also on for the mouse wheel" \
      "! awk '/^Section \"InputClass\"/{s=\"\"} /MatchIsPointer \"on\"/{s=\"m\"} /^EndSection/{s=\"\"} s==\"m\"' $INP | grep -q NaturalScrolling"
LID=/etc/systemd/logind.conf.d/10-simpleos-lid.conf
check "Closing the lid does not trigger sleep (logind, also on the charger)" \
      "grep -qx 'HandleLidSwitch=suspend' $LID && grep -qx 'HandleLidSwitchExternalPower=suspend' $LID && grep -qx 'HandleLidSwitchDocked=ignore' $LID && grep -qx '\[Login\]' $LID"
check "xfce4-power-manager does not leave the lid to logind" \
      "python3 -c 'import sys, xml.etree.ElementTree as E; r = E.parse(sys.argv[1]).getroot(); p = r.find(\"./property[@name=\x27xfce4-power-manager\x27]/property[@name=\x27logind-handle-lid-switch\x27]\"); assert p is not None and p.get(\"value\") == \"true\"' $XFPM &&
       grep -qa 'logind-handle-lid-switch' /usr/bin/xfce4-power-manager"
# Lock before sleeping (lid, power menu, systemctl suspend): the systemd-sleep hook locks every LightDM session
# via D-Bus (Session.Lock = dm-tool lock) and waits until the lock screen is in front (active VT), at most 3 s.
# #96: not a second time – not when the lock screen is in front already, a lock was just started (power menu "Sleep",
# marker of simpleos-power --lock-now) or xss-lock locks it; then it only waits and locks only if the lock screen never comes
# Debian 13 (systemd 256 and later): every sleep first freezes all user sessions, then runs the sleep hooks. A login screen
# that is just starting (locked, and the lid closed half a second later) then waits for the thaw and the hook waits for
# LightDM: 50 s until the computer sleeps, 50 s black screen after waking up. Every way to sleep has it switched off
check "sleep: systemd freezes the user sessions while the lock screen starts (computer sleeps only after 50 s)" \
      "(for u in suspend hibernate hybrid-sleep suspend-then-hibernate; do
           [ -f /usr/lib/systemd/system/systemd-\$u.service ] || exit 1
           cat /usr/lib/systemd/system/systemd-\$u.service.d/*.conf 2>/dev/null | grep -qx 'Environment=SYSTEMD_SLEEP_FREEZE_USER_SESSIONS=false' || exit 1; done) &&
       grep -qa SYSTEMD_SLEEP_FREEZE_USER_SESSIONS /usr/lib/systemd/systemd-sleep"
SL=/usr/lib/systemd/system-sleep/simpleos-lock
check "Lock before sleep: hook missing/not executable/syntax error" "[ -x $SL ] && sh -n $SL"
check "Lock before sleep: LightDM does not allow Session.Lock over D-Bus / busctl missing" \
      "grep -q 'send_interface=\"org.freedesktop.DisplayManager.Session\"' /usr/share/dbus-1/system.d/org.freedesktop.DisplayManager.conf && command -v busctl >/dev/null"
# Own folder, open for uid 1000: the hook reads and writes the marker as the folder's owner, never as root (GHSA-579f)
lk=$("$MKTEMP_BIN" -d /tmp/simpleos-lock.XXXXXX); chmod 0755 "$lk"   # not in VERIFY_TMP (0700: uid 1000 cannot enter it)
cat > "$lk/busctl" <<'MOCK'
#!/bin/sh
echo "busctl $*" >> "$LK/calls"
case "$*" in
    *" Sessions") # NOSESS1: only the first answer is empty (LightDM busy, #247)
        if [ -n "$NOSESS" ] || { [ -n "$NOSESS1" ] && [ ! -e "$LK/sess1" ] && : > "$LK/sess1"; }; then echo 'ao 0'
        else echo 'ao 1 "/org/freedesktop/DisplayManager/Session0"'; fi ;;
    *"Session UserName") echo 's "simple"' ;;
    *"Session Lock") # LOCKFAIL=all: LightDM refuses every Lock, =1: only the first one (#247)
        if [ "$LOCKFAIL" = all ] || { [ "$LOCKFAIL" = 1 ] && [ ! -e "$LK/lock1" ] && : > "$LK/lock1"; }; then exit 1; fi
        [ -n "$SWITCH" ] && { (/bin/sleep 0.3; echo tty8 > "$LK/active") & } ;;
esac
exit 0
MOCK
cat > "$lk/loginctl" <<'MOCK'
#!/bin/sh
echo "loginctl $*" >> "$LK/calls"
case "$*" in
    # NOVT: logind does not answer, so the hook knows no user and no VT; GREETER: only the login screen's session
    "list-sessions --no-legend") [ -n "$NOVT" ] || { [ -n "$GREETER" ] || echo "  3 1000 simple seat0 tty7"; echo " c1  110 lightdm seat0 tty8"; } ;;
    "show-session 3 -p VTNr --value") echo 7 ;;
    "show-session 3 -p Class --value") echo user ;;
    "show-session c1 -p Class --value") echo greeter ;;
esac
exit 0
MOCK
# XSS=1: xss-lock runs for the user (and locks: the login screen comes 0.3 s later, like after the sleep signal)
cat > "$lk/pgrep" <<'MOCK'
#!/bin/sh
[ -n "$XSS" ] || exit 1
(/bin/sleep 0.3; echo tty8 > "$LK/active") &
exit 0
MOCK
chmod 0755 "$lk/busctl" "$lk/loginctl" "$lk/pgrep"
# lockrun "variables" argument [active VT at the start] -> output in $lk/out, calls in $lk/calls, number of
# Session.Lock calls in $lk/locks, duration in tenths of a second in $lk/t; the marker of user 1000 in $lk/run/1000
lockrun() {
    echo "${3:-tty7}" > "$lk/active"; : > "$lk/calls"; mkdir -p "$lk/run/1000"; rm -f "$lk/sess1" "$lk/lock1"
    t0=$(date +%s%N)
    # shellcheck disable=SC2086
    $ENV -i LK="$lk" SIMPLEOS_BUSCTL="$lk/busctl" SIMPLEOS_LOGINCTL="$lk/loginctl" SIMPLEOS_PGREP="$lk/pgrep" \
        SIMPLEOS_TTY_ACTIVE="$lk/active" SIMPLEOS_RUN_USER="$lk/run" SIMPLEOS_LOCK_WAIT=10 SIMPLEOS_RELOCK="$lk/relock" \
        $1 sh $SL $2 suspend > "$lk/out" 2>&1
    echo "$? $(( ($(date +%s%N) - t0) / 100000000 ))" > "$lk/t"
    # 0 locks: grep -c exits 1, which would end this hook (set -e) without a word
    grep -c 'org.freedesktop.DisplayManager.Session Lock' "$lk/calls" > "$lk/locks" || true
}
mkdir -p "$lk/run/1000"; chown 1000:1000 "$lk/run/1000"   # like /run/user/1000
lockrun "SIMPLEOS_LIVE=0 SWITCH=1" pre
check "Lock before sleep: session not locked or no wait for the lock screen" \
      "[ \$(cat $lk/locks) -eq 1 ] && grep -q 'lock screen active (tty8)' $lk/out &&
       set -- \$(cat $lk/t) && [ \$1 -eq 0 ] && [ \$2 -ge 2 ] && [ \$2 -le 9 ]"
check "Lock before sleep: the lock is not noted (xss-lock's reaction to LightDM's Lock signal locks again, #96)" \
      "t=\$(cat $lk/run/1000/simpleos-lock) && [ \$((\$(date +%s) - t)) -le 2 ]"
rm -f "$lk/run/1000/simpleos-lock"
lockrun "SIMPLEOS_LIVE=0" pre
check "Lock before sleep: LightDM never switches -> sleep blocked, error exit or locked again" \
      "grep -q 'still not visible' $lk/out && [ \$(cat $lk/locks) -eq 1 ] && set -- \$(cat $lk/t) && [ \$1 -eq 0 ] && [ \$2 -le 25 ]"
# #247: a lock that did not happen is tried again after waking up (marker /run/simpleos-relock with the reason)
check "Lock before sleep: LightDM took the Lock but never switched -> no 'slow' marker for waking up (#247)" "[ \"\$(cat $lk/relock)\" = slow ]"
rm -f "$lk/run/1000/simpleos-lock"
lockrun "SIMPLEOS_LIVE=0" post
check "Lock after waking up: desktop still in front after a slow lock -> not waited and locked once (#247)" \
      "[ \$(cat $lk/locks) -eq 1 ] && [ ! -e $lk/relock ] && set -- \$(cat $lk/t) && [ \$1 -eq 0 ] && [ \$2 -ge 9 ]"
echo slow > "$lk/relock"; rm -f "$lk/run/1000/simpleos-lock"
(sleep 0.3; echo tty8 > "$lk/active") &
lockrun "SIMPLEOS_LIVE=0" post
check "Lock after waking up: LightDM finishes the slow lock by itself -> locked a second time (#96, #247)" \
      "[ \$(cat $lk/locks) -eq 0 ] && grep -q 'lock screen active (tty8)' $lk/out"
rm -f "$lk/run/1000/simpleos-lock"
lockrun "SIMPLEOS_LIVE=0 SWITCH=1 LOCKFAIL=1" pre
check "Lock before sleep: LightDM refuses the first Lock -> not asked again (#247)" \
      "[ \$(cat $lk/locks) -eq 2 ] && grep -q 'lock screen active (tty8)' $lk/out && [ ! -e $lk/relock ]"
rm -f "$lk/run/1000/simpleos-lock"
lockrun "SIMPLEOS_LIVE=0 LOCKFAIL=all" pre
check "Lock before sleep: LightDM refuses every Lock -> no 'refused' marker for waking up (#247)" \
      "[ \$(cat $lk/locks) -eq 2 ] && grep -q 'still not visible' $lk/out && [ \"\$(cat $lk/relock)\" = refused ] && set -- \$(cat $lk/t) && [ \$1 -eq 0 ]"
# Review 2026-12-18: the refused Lock must not leave its "locked a moment ago" note – the "post" run right behind it
# (a sleep that ended at once) took it for a lock on its way and locked nothing. So no rm of the note here.
check "Lock before sleep: a refused Lock leaves its 'locked a moment ago' note (waking up at once would not lock)" \
      "[ ! -e $lk/run/1000/simpleos-lock ]"
lockrun "SIMPLEOS_LIVE=0" post   # no SWITCH: its delayed "tty8" would reach the next runs
check "Lock after waking up: a refused lock is not done at once (#247)" \
      "[ \$(cat $lk/locks) -eq 1 ] && [ ! -e $lk/relock ] && set -- \$(cat $lk/t) && [ \$1 -eq 0 ] && [ \$2 -le 5 ]"
echo refused > "$lk/relock"
lockrun "SIMPLEOS_LIVE=0 SWITCH=1" post tty8
check "Lock after waking up: lock screen already in front -> locked again (#96, #247)" \
      "[ \$(cat $lk/locks) -eq 0 ] && grep -q 'already locked' $lk/out && [ ! -e $lk/relock ]"
echo refused > "$lk/relock"; date +%s > "$lk/run/1000/simpleos-lock"; chown 1000:1000 "$lk/run/1000/simpleos-lock"
lockrun "SIMPLEOS_LIVE=0 SWITCH=1" post
check "Lock after waking up: a lock started a moment ago is locked a second time (#96, #247)" \
      "[ \$(cat $lk/locks) -eq 0 ] && grep -q 'being locked already' $lk/out"
rm -f "$lk/run/1000/simpleos-lock"
# no VT known: nothing to wait for, but a refused Lock still gets its second try and the marker
lockrun "SIMPLEOS_LIVE=0 NOVT=1 LOCKFAIL=1" pre
check "Lock before sleep: VT unknown and the first Lock refused -> not asked again" \
      "[ \$(cat $lk/locks) -eq 2 ] && [ ! -e $lk/relock ]"
lockrun "SIMPLEOS_LIVE=0 NOVT=1 LOCKFAIL=all" pre
check "Lock before sleep: VT unknown and every Lock refused -> no second try or no marker for waking up" \
      "[ \$(cat $lk/locks) -eq 2 ] && [ \"\$(cat $lk/relock)\" = refused ]"
lockrun "SIMPLEOS_LIVE=0 NOVT=1" post
check "Lock after waking up: VT unknown -> the refused lock is not done" "[ \$(cat $lk/locks) -eq 1 ] && [ ! -e $lk/relock ]"
lockrun "SIMPLEOS_LIVE=0 NOVT=1" pre
check "Lock before sleep: VT unknown and the Lock accepted -> locked twice or a marker left" \
      "[ \$(cat $lk/locks) -eq 1 ] && [ ! -e $lk/relock ]"
lockrun "SIMPLEOS_LIVE=0 SWITCH=1 NOSESS1=1" pre
check "Lock before sleep: one empty answer of LightDM's session list -> not locked (#247)" \
      "[ \$(cat $lk/locks) -eq 1 ] && ! grep -q 'lock-sessions' $lk/calls && grep -q 'lock screen active (tty8)' $lk/out"
rm -f "$lk/run/1000/simpleos-lock"
echo tty8 > "$lk/active"
check "Lock before sleep: already locked (power menu) -> waited anyway" \
      "$ENV -i LK=$lk SIMPLEOS_LIVE=0 SIMPLEOS_BUSCTL=$lk/busctl SIMPLEOS_LOGINCTL=$lk/loginctl SIMPLEOS_PGREP=$lk/pgrep SIMPLEOS_TTY_ACTIVE=$lk/active SIMPLEOS_RUN_USER=$lk/run SIMPLEOS_LOCK_WAIT=30 timeout 1 sh $SL pre suspend >/dev/null 2>&1"
lockrun "SIMPLEOS_LIVE=0 SWITCH=1" pre tty8
check "Lock before sleep: lock screen already in front -> locked again (#96: LightDM starts a new login screen)" \
      "[ \$(cat $lk/locks) -eq 0 ] && grep -q 'already locked' $lk/out"
# power menu "Sleep": simpleos-power --lock-now locked a moment ago, LightDM switches 0.3 s later. The marker comes
# from the real simpleos-power: both read and write it through lib/simpleos/lock.sh (#213)
check "Lock before sleep: simpleos-power and the hook keep their own copy of the lock marker rules (lib/simpleos/lock.sh, #213)" \
      "grep -q '^LOCKLIB=/usr/local/lib/simpleos/lock.sh' $SL && grep -q '^LOCKLIB=/usr/local/lib/simpleos/lock.sh' /usr/local/bin/simpleos-power &&
       ! grep -q 'GRACE=\|date +%s >' $SL /usr/local/bin/simpleos-power && sh -n /usr/local/lib/simpleos/lock.sh"
echo tty7 > "$lk/active"; rm -rf "$lk/pw" "$lk/run/1000/simpleos-lock"; mkdir -p "$lk/pw"   # (the lock above left a marker)
$ENV -i WT="$lk/pw" XDG_RUNTIME_DIR="$lk/run/1000" XDG_VTNR=7 SIMPLEOS_TTY_ACTIVE="$lk/active" PATH="$wt/mock:$wt/sys" \
    "$wt/sys/sh" /usr/local/bin/simpleos-power --lock-now >/dev/null 2>&1 || true
# simpleos-power runs as the user in the session (here as root): its marker (mktemp, 0600) belongs to that user
chown 1000:1000 "$lk/run/1000/simpleos-lock" 2>/dev/null || true
check "Lock before sleep: simpleos-power --lock-now leaves no marker the hook can read (#96, #213)" \
      "grep -qx 'dm-tool lock' $lk/pw/power && t=\$(cat $lk/run/1000/simpleos-lock) && [ \$((\$(date +%s) - t)) -le 2 ]"
(sleep 0.3; echo tty8 > "$lk/active") &
lockrun "SIMPLEOS_LIVE=0 SWITCH=1" pre
check "Lock before sleep: a lock started just now (power menu Sleep) is locked a second time (#96)" \
      "[ \$(cat $lk/locks) -eq 0 ] && grep -q 'being locked already' $lk/out && grep -q 'lock screen active (tty8)' $lk/out"
date +%s > "$lk/run/1000/simpleos-lock"
lockrun "SIMPLEOS_LIVE=0" pre
check "Lock before sleep: a lock was just started but the lock screen never comes -> not locked after all" \
      "[ \$(cat $lk/locks) -eq 1 ] && grep -q 'did not come' $lk/out && set -- \$(cat $lk/t) && [ \$1 -eq 0 ]"
echo $(($(date +%s) - 10)) > "$lk/run/1000/simpleos-lock"
lockrun "SIMPLEOS_LIVE=0 SWITCH=1" pre
check "Lock before sleep: an old lock (unlocked since) keeps the hook from locking" \
      "[ \$(cat $lk/locks) -eq 1 ] && ! grep -q 'did not come' $lk/out"
rm -f "$lk/run/1000/simpleos-lock"   # the lock above left a fresh one
lockrun "SIMPLEOS_LIVE=0 SWITCH=1 XSS=1" pre
check "Lock before sleep: locked a second time although xss-lock locks on the sleep signal (lid, #96)" \
      "[ \$(cat $lk/locks) -eq 0 ] && grep -q 'locked by xss-lock' $lk/out && grep -q 'lock screen active (tty8)' $lk/out"
# GHSA-579f-4xx5-rmmj: the runtime folder belongs to the user – a symlink there as the marker must not make root write
# or chown its target (local root: any file created or given to the user). Also a FIFO must not hold up sleeping.
rm -f "$lk/run/1000/simpleos-lock"; mkdir -p "$lk/target"
ln -s "$lk/target/new" "$lk/run/1000/simpleos-lock"; echo old > "$lk/target/old"
lockrun "SIMPLEOS_LIVE=0 SWITCH=1" pre
check "Lock before sleep: a symlink as the marker makes root create a file elsewhere (GHSA-579f, local root)" \
      "[ ! -e $lk/target/new ] && [ \$(cat $lk/locks) -eq 1 ]"
check "Lock before sleep: the marker in place of a symlink is not a new file of the user (written as root?)" \
      "[ -f $lk/run/1000/simpleos-lock ] && [ ! -L $lk/run/1000/simpleos-lock ] &&
       [ \"\$(stat -c %u $lk/run/1000/simpleos-lock)\" = 1000 ] && t=\$(cat $lk/run/1000/simpleos-lock) &&
       [ \$((\$(date +%s) - t)) -le 2 ]"
ln -sfn "$lk/target/old" "$lk/run/1000/simpleos-lock"
lockrun "SIMPLEOS_LIVE=0 SWITCH=1" pre
check "Lock before sleep: a symlink as the marker makes root overwrite or chown its target (GHSA-579f, local root)" \
      "[ \"\$(cat $lk/target/old)\" = old ] && [ \"\$(stat -c %u $lk/target/old)\" = 0 ]"
rm -f "$lk/run/1000/simpleos-lock"; mkfifo "$lk/run/1000/simpleos-lock"
lockrun "SIMPLEOS_LIVE=0 SWITCH=1" pre
check "Lock before sleep: a FIFO as the marker holds up sleeping" \
      "set -- \$(cat $lk/t) && [ \$1 -eq 0 ] && [ \$2 -le 9 ] && [ \$(cat $lk/locks) -eq 1 ] && [ -f $lk/run/1000/simpleos-lock ]"
rm -f "$lk/run/1000/simpleos-lock"; chown 0:0 "$lk/run/1000"
lockrun "SIMPLEOS_LIVE=0 SWITCH=1" pre
check "Lock before sleep: root writes the marker into a runtime folder that does not belong to the user" \
      "[ ! -e $lk/run/1000/simpleos-lock ] && [ \$(cat $lk/locks) -eq 1 ]"
chown 1000:1000 "$lk/run/1000"
check "Lock before sleep: the hook writes into the user's runtime folder as root (chown/redirect, GHSA-579f)" \
      "! grep -v '^ *#' $SL | grep -q 'chown' && grep -q 'setpriv --reuid' $SL"
rm -f "$lk/relock"
lockrun "SIMPLEOS_LIVE=0 SWITCH=1" post
check "Lock before sleep: also called after waking up ('post') without a lock that failed" "[ ! -s $lk/calls ]"
lockrun "SIMPLEOS_LIVE=1 SWITCH=1" pre
check "Lock before sleep: live session locked (the live user has no password)" "[ ! -s $lk/calls ]"
lockrun "SIMPLEOS_LIVE=0 NOSESS=1" pre
check "Lock before sleep: without a LightDM session no fallback to loginctl lock-sessions" \
      "grep -qx 'loginctl lock-sessions' $lk/calls && set -- \$(cat $lk/t) && [ \$1 -eq 0 ]"
check "Lock before sleep: without a LightDM session no marker to lock again after waking up (#247)" "[ \"\$(cat $lk/relock)\" = nosessions ]"
rm -f "$lk/relock"
lockrun "SIMPLEOS_LIVE=0 NOSESS=1 GREETER=1" pre
check "Lock before sleep: the login screen alone (nobody signed in) leaves a marker to lock again after waking up (#265)" \
      "[ ! -e $lk/relock ] && grep -qx 'loginctl show-session c1 -p Class --value' $lk/calls"
rm -rf "${lk:?}"
# #97: power button on the lock screen = sleep (before: logind shut down at once – the session's inhibitor only counts
# while it is the active one), at the login screen with nobody signed in = shut down, on the desktop = the power menu
PK=/usr/local/sbin/simpleos-power-key
PKU=/etc/systemd/system/simpleos-power-key@.service
PKR=/etc/udev/rules.d/62-simpleos-power-key.rules
check "Power button: simpleos-power-key missing/not executable/syntax error" "[ -x $PK ] && sh -n $PK"
# dd's iflag=nonblock stays on the shared descriptor: the next blocking read failed and the service ended after the
# first sleep (found in the VM – a file as the device cannot show it)
check "Power button: simpleos-power-key ends after the first sleep (dd iflag=nonblock on the device)" "! grep -v '^ *#' $PK | grep -q 'iflag=nonblock'"
check "Power button: the service does not hold logind's handle-power-key inhibitor around simpleos-power-key" \
      "grep -q '^ExecStart=/usr/bin/systemd-inhibit --what=handle-power-key .*--mode=block /usr/local/sbin/simpleos-power-key /dev/input/%I\$' $PKU &&
       grep -qx 'BindsTo=dev-input-%i.device' $PKU && [ -x /usr/bin/systemd-inhibit ]"
check "Power button: udev does not start the service for the ACPI power button" \
      "grep -q 'ATTRS{name}==\"Power Button\".*TAG+=\"systemd\".*ENV{SYSTEMD_WANTS}+=\"simpleos-power-key@%k.service\"' $PKR"
check "Power button: update to 1.0.7 starts the service only after a restart (migration 080)" \
      "[ -x /usr/share/simpleos/edition/migrations/system/080-power-key ] && grep -q 'udevadm trigger --action=change' /usr/share/simpleos/edition/migrations/system/080-power-key"
pk=$wt/pk; mkdir -p "$pk"
# PKMODE: desktop = the user's X session in front; locked = the greeter in front, the user online; nobody = greeter
# in front, the user's session only "closing" (signed out, processes kept)
cat > "$pk/loginctl" <<'MOCK'
#!/bin/sh
case "$*" in
    "show-seat seat0 -p ActiveSession --value") [ "$PKMODE" = desktop ] && echo 3 || echo c2 ;;
    "list-sessions --no-legend") echo "  3 1000 simple seat0 tty7"; echo " c2  110 lightdm seat0 tty8" ;;
    "show-session 3 -p Class --value") echo user ;;
    "show-session 3 -p Type --value") echo x11 ;;
    "show-session 3 -p State --value") case "$PKMODE" in desktop) echo active ;; locked) echo online ;; *) echo closing ;; esac ;;
    "show-session c2 -p Class --value") echo greeter ;;
    "show-session c2 -p Type --value") echo x11 ;;
    "show-session c2 -p State --value") [ "$PKMODE" = desktop ] && echo online || echo active ;;
esac
MOCK
printf '#!/bin/sh\necho "systemctl $*" >> "$PKOUT"\n' > "$pk/systemctl"
# the inhibitors (#249, #271): its own, Simple OS's helpers (PKBUSY=upd), the installer (PKBUSY=inst)
cat > "$pk/inhibit" <<'MOCK'
#!/bin/sh
[ "$*" = "--list --no-legend --no-pager" ] || exit 1
echo 'Simple OS      0    root  812  systemd-inhibit handle-power-key                   Power button: sleep on the lock screen block'
[ "$PKBUSY" = upd ] && echo 'Simple OS      0    root  4242 systemd-inhibit shutdown:sleep:handle-lid-switch   Installing software                    block'
[ "$PKBUSY" = inst ] && echo 'Simple OS installer 1000 simple 900 systemd-inhibit shutdown:sleep:idle:handle-power-key Installing Simple OS – switching off now can leave the disk unable to start block'
exit 0
MOCK
chmod 0755 "$pk/loginctl" "$pk/systemctl" "$pk/inhibit"
# one struct input_event (64 bit): 16 bytes time, type, code, value
pkev() { printf '\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0\0'; printf "\\$(printf %03o "$1")\\000\\$(printf %03o "$2")\\000\\$(printf %03o "$3")\\000\\000\\000"; }
# power button pressed + released (with SYN), then the press that wakes the computer
{ pkev 1 116 1; pkev 0 0 0; pkev 1 116 0; pkev 0 0 0; pkev 1 116 1; pkev 0 0 0; } > "$pk/press"
# other keys, a held key (value 2), a release only
{ pkev 1 115 1; pkev 1 116 2; pkev 1 116 0; pkev 4 4 116; } > "$pk/other"
pkrun() {   # mode events
    : > "$pk/out"
    $ENV -i PKMODE="$1" PKOUT="$pk/out" SIMPLEOS_LOGINCTL="$pk/loginctl" SIMPLEOS_SYSTEMCTL="$pk/systemctl" \
        SIMPLEOS_POWER_KEY_PAUSE=0 SIMPLEOS_INHIBIT="$pk/inhibit" PKBUSY="${PKBUSY:-}" timeout 10 sh $PK "$pk/$2" > "$pk/log" 2>&1
    echo $? > "$pk/rc"
}
pkrun locked press
check "Power button on the lock screen: not sleep (#97), or the wake-up press slept again" \
      "[ \"\$(cat $pk/out)\" = 'systemctl suspend' ] && [ \$(cat $pk/rc) -eq 0 ]"
PKBUSY=upd pkrun locked press
check "Power button on the lock screen while Simple OS installs updates: sleeps anyway (#249: root ignores the inhibitor)" \
      "[ ! -s $pk/out ] && grep -q 'installing or restoring' $pk/log"
PKBUSY=upd pkrun nobody press
check "Power button at the login screen while Simple OS installs updates: shuts down anyway (#249)" "[ ! -s $pk/out ]"
PKBUSY=inst pkrun locked press
check "Power button: the installer's inhibitor taken for an update (#271)" "[ \"\$(cat $pk/out)\" = 'systemctl suspend' ]"
pkrun nobody press
check "Power button at the login screen with nobody signed in (a signed-out session closing): not shut down" \
      "grep -qx 'systemctl poweroff' $pk/out && ! grep -q suspend $pk/out"
pkrun desktop press
check "Power button on the desktop: simpleos-power-key acts itself instead of leaving it to the power menu" \
      "[ ! -s $pk/out ] && grep -q 'desktop in front' $pk/log"
pkrun locked other
check "Power button: another key, a held or released power button acts" "[ ! -s $pk/out ]"
rc=0; $ENV -i timeout 5 sh $PK "$pk/missing" >/dev/null 2>&1 || rc=$?
check "Power button: a missing device is not an error (systemd restarts it forever silently)" "[ $rc -eq 1 ]"
rm -rf "${pk:?}"
# Compositor launcher (autostart and Do Not Disturb)
printf '#!/bin/sh\necho "picom $*" >> "$WT/picomcalls"\n[ -n "$PICOM_FAIL" ] && [ ! -e "$WT/failed" ] && { touch "$WT/failed"; exit 1; }\nexit 0\n' > "$wt/mock/picom"
printf '#!/bin/sh\nexit ${PGREP_RC:-1}\n' > "$wt/mock/pgrep"
printf '#!/bin/sh\necho "pkill $*" >> "$WT/pkill"\n' > "$wt/mock/pkill"
chmod 0755 "$wt/mock/picom" "$wt/mock/pgrep" "$wt/mock/pkill"
PC=/usr/local/bin/simpleos-picom
printf '#!/bin/sh\n[ -n "$GL_RENDERER" ] || exit 1\nprintf "direct rendering: Yes\\nOpenGL renderer string: %%s\\n" "$GL_RENDERER"\n' > "$wt/mock/glxinfo"
chmod 0755 "$wt/mock/glxinfo"
hcase "$PC --start" "start picom (real hardware: fullscreen unredirect)" "" "GL_RENDERER=Mesa_Intel(R)_UHD_Graphics" "" 'grep -qx "picom -b --unredir-if-possible" $S/picomcalls'
hcase "$PC --start" "only llvmpipe -> software configuration without effects" "" "GL_RENDERER=llvmpipe_(LLVM_15.0.6,_256_bits)" "" \
    'grep -qx "picom -b --config /usr/share/simpleos/picom-software.conf" $S/picomcalls && ! grep -q unredir $S/picomcalls'
hcase "$PC --start" "no GLX -> software configuration" "" "" "" 'grep -qx "picom -b --config /usr/share/simpleos/picom-software.conf" $S/picomcalls'
hcase "$PC --start" "without glxinfo, no VM -> GLX" "glxinfo" "" "" 'grep -qx "picom -b --unredir-if-possible" $S/picomcalls'
hcase "$PC --start" "software configuration fails -> xrender without VSync" "" "PICOM_FAIL=1" "" \
    'sed -n 2p $S/picomcalls | grep -qx "picom -b --backend xrender --no-vsync"'
hcase "$PC --mode" "llvmpipe detected as software" "" "GL_RENDERER=llvmpipe" "" 'grep -qx "software llvmpipe" $S/out'
hcase "$PC --start" "without VSync support -> fallback" "" "PICOM_FAIL=1 GL_RENDERER=AMD_Radeon" "" 'sed -n 2p $S/picomcalls | grep -qx "picom -b --unredir-if-possible --no-vsync"'
hcase "$PC --start" "already running -> no second one" "" "PGREP_RC=0" "" '[ ! -e $S/picomcalls ]'
hcase "$PC --stop" "stop (only this account'"'"'s picom, #274)" "" "PGREP_RC=0" "" 'grep -qx "pkill -u $(id -u) -x picom" $S/pkill'
rm -f "$wt/mock/pgrep" "$wt/mock/pkill" "$wt/mock/glxinfo"
for home in /etc/skel /home/simple; do
    check "autostart: picom not via simpleos-picom in $home" \
          "grep -qx 'simpleos-picom --start' '$home/.config/openbox/autostart' && ! grep -q '^picom ' '$home/.config/openbox/autostart'"
done
check "simpleos-picom: xrender fallback missing" "grep -q 'picom -b --backend xrender --no-vsync' $PC"

