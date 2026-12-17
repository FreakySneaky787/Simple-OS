"""Network for the Setup Wizard and the Control Center (#199): NetworkManager through nmcli, no GTK.

The same logic as simpleos-wifi, for the GTK pages. All calls catch errors: if nmcli is missing or hangs, the page
shows "not connected" instead of crashing. SIMPLEOS_WIZARD_DRYRUN=1: connect_wifi() only prints what it would do.
"""
import os
import subprocess
import sys
from pathlib import Path

from .i18n import _

DRYRUN = os.environ.get("SIMPLEOS_WIZARD_DRYRUN") == "1"
TOOL = Path(sys.argv[0]).name or "simpleos"   # who logs: simpleos-welcome-wizard or simpleos-control-center


def nmcli(*args, timeout=15, input=None):
    try:
        # English messages (states, "enabled"/"disabled" are compared below), UTF-8 for names with umlauts
        return subprocess.run(["nmcli", *args], capture_output=True, text=True, timeout=timeout, input=input,
                              env=dict(os.environ, LC_ALL="C.UTF-8"))
    except (OSError, subprocess.TimeoutExpired) as err:
        return subprocess.CompletedProcess(["nmcli", *args], 1, "", str(err))


def split_terse(line):
    """nmcli -t: fields separated by ':', ':' and '\\' in values escaped with '\\'."""
    fields, cur, escaped = [], "", False
    for ch in line:
        if escaped:
            cur, escaped = cur + ch, False
        elif ch == "\\":
            escaped = True
        elif ch == ":":
            fields.append(cur)
            cur = ""
        else:
            cur += ch
    fields.append(cur)
    return fields


def ipv4(dev):
    try:
        out = subprocess.run(["ip", "-4", "-o", "addr", "show", "dev", dev, "scope", "global"],
                             capture_output=True, text=True, timeout=5).stdout.split()
        return out[3].split("/")[0] if len(out) > 3 else ""
    except (OSError, subprocess.TimeoutExpired):
        return ""


def network_state():
    """{'wifi': device|None, 'radio': bool, 'kind': 'wifi'|'ethernet'|None, 'name': connection, 'ip': IPv4}"""
    state = {"wifi": None, "radio": True, "kind": None, "name": "", "ip": ""}
    for line in nmcli("-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device").stdout.splitlines():
        dev, typ, st, conn = (split_terse(line) + ["", "", "", ""])[:4]
        if typ == "wifi" and not state["wifi"]:
            state["wifi"] = dev
        if typ in ("wifi", "ethernet") and st.startswith("connected") and not state["kind"]:
            state.update(kind=typ, name=conn, ip=ipv4(dev))
    state["radio"] = nmcli("radio", "wifi").stdout.strip() != "disabled"
    return state


def wifi_networks(dev, rescan="auto"):
    """[(ssid, signal, secured, in_use)] – one line per network, the connected and strongest first."""
    best = {}
    out = nmcli("-t", "-f", "IN-USE,SIGNAL,SECURITY,SSID", "device", "wifi", "list", "ifname", dev,
                "--rescan", rescan, timeout=30).stdout
    for line in out.splitlines():
        in_use, signal, security, ssid = (split_terse(line) + ["", "", "", ""])[:4]
        if not ssid:
            continue  # hidden networks
        sig = int(signal) if signal.isdigit() else 0
        old = best.get(ssid)
        if not old or sig > old[1] or in_use == "*":
            best[ssid] = (ssid, max(sig, old[1] if old else 0), security not in ("", "--"),
                          in_use == "*" or bool(old and old[3]))
    return sorted(best.values(), key=lambda n: (not n[3], -n[1]))


def network_view(state, nets, other_network=False):
    """What the Internet page shows. Online: only "You're online" and Next – the Wi-Fi list stays hidden until
    "Use a different network" is clicked (other_network). Offline: the Wi-Fi list with numbered steps. The
    connected network can't be disconnected here (nobody should end up offline in a setup wizard).
    No interface names. Returns: status, online, hint, show_list, rows [(ssid, info, secured, in_use)], action
    (button text or None = no button)"""
    has_wifi, radio = bool(state.get("wifi")), bool(state.get("radio", True))
    current = next((n[0] for n in nets if n[3]), "")
    kind = state.get("kind")
    if kind == "wifi":
        status = _("You're online – connected to {network}").format(network=current or state.get('name') or 'Wi-Fi')
    elif kind == "ethernet":
        status = _("You're online – connected with a network cable")
    else:
        status = _("Not connected yet")
    rows = [(ssid, _("Connected") if in_use else signal_word(signal) + (_(" · needs password") if secured else _(" · open")),
             secured, in_use)
            for ssid, signal, secured, in_use in nets]
    show_list = has_wifi and radio and (not kind or other_network)
    if kind and not show_list:
        hint = _("Click Next to continue.")
        action = _("Use a different network") if has_wifi and radio else None
    elif not has_wifi:
        hint = _("This computer has no Wi-Fi. Plug in a network cable – it connects by itself.")
        action = _("Check again")
    elif not radio:
        hint = _("Wi-Fi is turned off. Click \"Turn on Wi-Fi\" to see the networks around you.")
        action = _("Turn on Wi-Fi")
    elif not rows:
        hint = _("No Wi-Fi networks found nearby. Move closer to your router and click \"Search again\".")
        action = _("Search again")
    elif kind:
        hint = _("To switch, click another network, type its password if it needs one, then click Connect.")
        action = _("Search again")
    else:
        hint = (_("1. Click your Wi-Fi network.   2. Type its password (often on a sticker on your router).   "
                "3. Click Connect."))
        action = _("Search again")
    return {"status": status, "online": bool(kind), "hint": hint, "show_list": show_list,
            "rows": rows, "action": action}


def signal_word(signal):
    return _("Strong signal") if signal >= 70 else _("Good signal") if signal >= 40 else _("Weak signal")


def wifi_profiles(name=None):
    """Saved Wi-Fi profiles as (uuid, name), only those called NAME if given. "--escape no" with NAME last: nmcli -t
    writes ':' and '\\' escaped, so "Cafe: Guest" never matched; only Wi-Fi profiles – a VPN or cable profile with
    the same name is never touched (#228)."""
    found = []
    for line in nmcli("-t", "--escape", "no", "-f", "UUID,TYPE,NAME", "connection", "show").stdout.splitlines():
        uuid, _sep, rest = line.partition(":")
        ctype, _sep, cname = rest.partition(":")
        if ctype == "802-11-wireless" and (name is None or cname == name):
            found.append((uuid, cname))
    return found


def saved_networks():
    """Names of the saved Wi-Fi profiles."""
    return [cname for _uuid, cname in wifi_profiles()]


def connect_wifi(dev, ssid, password, secured=False):
    """(ok, message in plain language). A saved network without a new password: its profile. Otherwise always a new
    profile under a name of its own; only when it works does it replace the saved one (#228: "device wifi connect" on
    a saved network writes the new password into it even when the attempt fails, and before, the saved profile was
    deleted first – a typo or a router that was just restarting cost the stored password, fixed IP and DNS)."""
    if DRYRUN:
        print(f"DRYRUN: nmcli device wifi connect {ssid} ifname {dev}", flush=True)
        return True, _("Connected to {ssid}. You're online.").format(ssid=ssid)
    old = [uuid for uuid, _name in wifi_profiles(ssid)]
    if old and not password:
        if nmcli("--wait", "20", "connection", "up", "uuid", old[0], timeout=40).returncode == 0:
            return True, _("Connected to {ssid}. You're online.").format(ssid=ssid)
        if secured:
            return False, _("That didn't work. The saved password may be wrong – please type the password and try again.")
    tmp = f"{ssid} (new {os.getpid()})"
    cmd = ["--wait", "30", "device", "wifi", "connect", ssid, "ifname", dev, "name", tmp]
    if password:
        cmd = ["--ask", *cmd]    # nmcli asks for the password and reads it from stdin – never on the command line
    result = nmcli(*cmd, timeout=60, input=f"{password}\n" if password else None)
    new = [uuid for uuid, _name in wifi_profiles(tmp)]
    if result.returncode == 0:
        for uuid in old:
            nmcli("connection", "delete", "uuid", uuid)
        for uuid in new:
            nmcli("connection", "modify", "uuid", uuid, "connection.id", ssid)
        return True, _("Connected to {ssid}. You're online.").format(ssid=ssid)
    print(f"{TOOL}: connect {ssid}: {result.stderr.strip()}", file=sys.stderr)
    for uuid in new:   # only the profile of this attempt goes – a saved one stays as it was
        nmcli("connection", "delete", "uuid", uuid)
    if password:
        return False, _("That didn't work. The password may be wrong – please check it and try again.")
    if saved and secured:
        return False, _("That didn't work. The saved password may be wrong – please type the password and try again.")
    return False, _("That didn't work. Move closer to your router and try again.")
