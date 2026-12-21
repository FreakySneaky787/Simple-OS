"""Control Center logic, no GTK (#200): Wi-Fi (nmcli through the Setup Wizard's functions) and Bluetooth (simpleos-bluetooth).
The program re-exports every name; the window reaches them as `c.NAME`."""
import glob
import os
import re

from simpleos.i18n import _
from simpleos import network
from simpleos.run import run as cmd


# ------------------------------------------------------------------ Wi-Fi (nmcli through the Setup Wizard's functions)
def wifi_view(state, nets):
    """What the Wi-Fi page shows. Its own view, not the Setup Wizard's network_view() (that one hides the list while
    online and never offers Disconnect – #76): the list of networks whenever there is Wi-Fi and it is on, online or
    not; the connected network offers Disconnect, every other one Connect (= switch networks). No interface names.
    state = network_state(), nets = wifi_networks() of the wizard.
    Returns: status, hint, rows [(ssid, info, secured, in_use, button text)]"""
    has_wifi, radio, kind = bool(state.get("wifi")), bool(state.get("radio", True)), state.get("kind")
    current = next((n[0] for n in nets if n[3]), "")
    if kind == "wifi":
        status = _('Connected to {network}').format(network=current or state.get('name') or 'Wi-Fi')
    elif kind == "ethernet":
        status = _("Connected with a network cable")
    else:
        status = _("Not connected")
    rows = []
    if has_wifi and radio:
        for ssid, signal, secured, in_use in nets:
            word = network.signal_word(signal)
            rows.append((ssid, _("Connected") if in_use else word + (_(" · needs password") if secured else _(" · open")),
                         secured, in_use, _("Disconnect") if in_use else _("Connect")))
    if not has_wifi:
        hint = (_("This computer has no Wi-Fi.") if kind else
                _("This computer has no Wi-Fi. Plug in a network cable – it connects by itself."))
    elif not radio:
        hint = _("Wi-Fi is turned off. Turn it on with the switch to see the networks around you.")
    elif not rows:
        hint = _("No Wi-Fi networks found nearby. Move closer to your router and click Refresh.")
    elif any(r[3] for r in rows):
        hint = _("To switch, click Connect next to another network.")
    else:
        hint = (_("Click Connect next to your network and type its password if it asks for one "
                "(often on a sticker on your router)."))
    return {"status": status, "hint": hint, "rows": rows}


def change_band(nmcli, name, key):
    """Wi-Fi → Wi-Fi band for the connected profile NAME: key auto | a (5 GHz) | bg (2.4 GHz). "ok", "restored" or
    "failed". #243: if the network does not come back with the new band (no 5 GHz at this router, out of its range), the
    old value is written back and the connection brought up again – before, the profile kept the band for good, the
    computer stayed offline and the chooser (only shown while connected) was gone. "id NAME" everywhere: a profile
    called "id", "uuid" or "path" was read as that keyword."""
    old = nmcli("-g", "802-11-wireless.band", "connection", "show", "id", name).stdout.strip()
    if nmcli("connection", "modify", "id", name, "802-11-wireless.band", "" if key == "auto" else key).returncode != 0:
        return "failed"
    if nmcli("--wait", "30", "connection", "up", "id", name, timeout=45).returncode == 0:
        return "ok"
    nmcli("connection", "modify", "id", name, "802-11-wireless.band", old)
    nmcli("--wait", "30", "connection", "up", "id", name, timeout=45)
    return "restored"


def disconnect_wifi(nmcli, dev):
    """(ok, message) – nmcli = network.nmcli (English messages, never raises)."""
    ok = nmcli("device", "disconnect", dev, timeout=30).returncode == 0
    return ok, _("Disconnected.") if ok else _("Could not disconnect. Please try again.")


# ------------------------------------------------------------------ Bluetooth (bluetoothctl)
def bt(*args, timeout=15):
    return cmd("bluetoothctl", *args, timeout=timeout)


def bt_state():
    """(adapter present, switched on) – the kernel's list first: without an adapter bluetoothctl waits 15 s for a
    service that does not run (#274; test: SIMPLEOS_BT_SYS)"""
    if not glob.glob(os.environ.get("SIMPLEOS_BT_SYS", "/sys/class/bluetooth") + "/hci*") or not re.search(r"^Controller ", bt("list").stdout, re.M):
        return False, False
    return True, "Powered: yes" in bt("show").stdout


BLUETOOTH = "/usr/local/bin/simpleos-bluetooth"


def _bt_rows(out):
    """Rows of simpleos-bluetooth --devices/--scan -> [(mac, name, connected, kind, paired, battery % or None)]"""
    result = []
    for line in out.splitlines():
        f = line.split("\t")
        if len(f) == 6 and f[0]:
            result.append((f[0], f[1], f[2] == "1", f[3], f[4] == "1", int(f[5]) if f[5].isdigit() else None))
    return result


def bt_devices():
    """The paired devices – the list of the Bluetooth flyout, not a copy of it (#212: one "info" per device there)."""
    return _bt_rows(cmd(BLUETOOTH, "--devices", timeout=60).stdout)


def bt_scan(seconds=10):
    return _bt_rows(cmd(BLUETOOTH, "--scan", str(seconds), timeout=seconds + 60).stdout)


def bt_subtitle(kind, connected, battery):
    return kind + (_(" · Connected") if connected else "") + (_(' · Battery {battery} %').format(battery=battery) if connected and battery is not None else "")


def bt_pair(mac):
    """Pair, trust, connect like the flyout (BlueZ agent for codes if blueman-applet runs); True = connected."""
    return cmd(BLUETOOTH, "--pair", mac, timeout=180).returncode == 0
