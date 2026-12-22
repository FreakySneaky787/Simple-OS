"""Control Center pages: Wi-Fi and Bluetooth (#200)"""
import shutil

import gi

gi.require_version("Gtk", "3.0")
from gi.repository import Gtk  # noqa: E402

from simpleos.i18n import _  # noqa: E402
from simpleos import network  # noqa: E402
from simpleos.gtkui import bg, button, card, label  # noqa: E402
from simpleos.run import run as cmd  # noqa: E402
from simpleos.cc.base import Page, spawn_button  # noqa: E402

c = None   # the simpleos-control-center program: its logic and lists (simpleos.cc.window.run() sets it)


class WifiPage(Page):
    title = _("Wi-Fi")

    def refresh(self):
        self.clear()
        self.w = network
        spin = Gtk.Spinner(active=True)
        self.put(spin)
        self.note(_("Searching for networks…"))
        self.show_all_now()
        w = self.w

        def work():
            s = w.network_state()
            band = ""
            if s["kind"] == "wifi" and s["name"]:
                band = w.nmcli("-g", "802-11-wireless.band", "connection", "show", "id", s["name"]).stdout.strip()
            return s, (w.wifi_networks(s["wifi"]) if s["wifi"] and s["radio"] else []), band
        bg(work, self.show)

    def show(self, res):
        self.clear()
        if isinstance(res, Exception):
            self.note(_('Wi-Fi could not be read: {res}').format(res=res))
            return self.show_all_now()
        state, nets, band = res
        self.dev = state["wifi"]
        view = c.wifi_view(state, nets)
        radio = Gtk.Switch(active=bool(state["radio"]), sensitive=bool(state["wifi"]))
        radio.connect("notify::active", lambda s, _p: bg(
            lambda on=s.get_active(): self.w.nmcli("radio", "wifi", "on" if on else "off"), lambda _r: self.refresh()))
        self.put(card([(view["status"], view["hint"], radio if state["wifi"] else None)]))
        if state["kind"] == "wifi" and state["name"]:
            # Some routers' 5 GHz channel (wide, with radar detection) is unstable: downloads drop to a few kB/s although
            # signal and link rate look perfect; 2.4 GHz is slower at best but steady (found on a Sunrise router)
            combo = Gtk.ComboBoxText()
            for key, text in (("auto", _("Automatic")), ("a", _("5 GHz only")), ("bg", _("2.4 GHz only"))):
                combo.append(key, text)
            combo.set_active_id(band if band in ("a", "bg") else "auto")
            combo.connect("changed", lambda c: self.set_band(state["name"], c.get_active_id()))
            self.put(card([(_("Wi-Fi band"), _("If downloads keep dropping to a crawl although the signal is strong, try "
                            "2.4 GHz – the 5 GHz channel of some routers is unstable"), combo)]))
        rows = []
        for ssid, info, secured, in_use, act in view["rows"]:
            rows.append((ssid, info, button(act, lambda s=ssid, sec=secured, u=in_use: self.click(s, sec, u),
                                            None if in_use else "suggested-action")))
        if rows:
            self.put(card(rows))
        self.put(card([(_("Search again"), None, button(_("Refresh"), self.refresh)),
                       (_("More network options"), _("Wired, VPN, hidden networks"),
                        spawn_button(_("Open"), "nm-connection-editor"))]))
        self.show_all_now()

    def set_band(self, name, key):
        if not key:
            return

        def done(res):
            if res == "restored":
                self.win.error(_("This network did not connect with that Wi-Fi band, so the previous setting is back."))
            elif res != "ok":
                self.win.error(_("The Wi-Fi band could not be changed."))
            self.refresh()
        bg(lambda: c.change_band(self.w.nmcli, name, key), done)

    def click(self, ssid, secured, in_use, ask=False):
        dev = self.dev   # the Wi-Fi device of the shown list (rows only exist when there is one)
        if in_use:
            return bg(lambda: c.disconnect_wifi(self.w.nmcli, dev), self.done)
        password = ""
        # ask for the password: a new network – or the saved password just did not work (ask)
        if secured and (ask or ssid not in self.w.saved_networks()):
            password = self.win.ask_password(ssid)
            if password is None:
                return self.refresh()
        retry = secured and not password   # saved profile tried without a new password

        def done(res):
            if retry and isinstance(res, tuple) and not res[0]:
                return self.click(ssid, secured, False, ask=True)
            self.done(res)
        bg(lambda: self.w.connect_wifi(dev, ssid, password, secured), done)

    def done(self, res):
        if isinstance(res, tuple) and not res[0]:
            self.win.error(res[1])
        self.refresh()

class BluetoothPage(Page):
    title = _("Bluetooth")

    def refresh(self):
        self.clear()
        if not shutil.which("bluetoothctl"):
            self.note(_("Bluetooth is not available (bluez missing)."))
            return self.show_all_now()
        self.show_all_now()
        bg(lambda: (c.bt_state(), c.bt_devices()), self.show)

    def show(self, res):
        self.clear()
        if isinstance(res, Exception):
            self.note(_('Bluetooth could not be read: {res}').format(res=res))
            return self.show_all_now()
        (adapter, powered), devs = res
        if not adapter:
            self.note(_("No Bluetooth adapter found. Virtual machines and many desktop PCs have none – "
                      "a USB Bluetooth stick adds it."))
            return self.show_all_now()
        sw = Gtk.Switch(active=powered)
        sw.connect("notify::active", lambda s, _p: bg(
            lambda on=s.get_active(): (cmd("rfkill", "unblock", "bluetooth") if on else None,
                                       c.bt("power", "on" if on else "off")), lambda _r: self.refresh()))
        self.put(card([(_("Bluetooth"), _("On") if powered else _("Off"), sw)]))
        if powered:
            rows = []
            for mac, name, conn, kind, _p, battery in devs:
                acts = Gtk.Box(spacing=6)
                acts.pack_start(button(_("Disconnect") if conn else _("Connect"), lambda m=mac, on=conn: bg(
                    lambda: c.bt("disconnect" if on else "connect", m, timeout=30), lambda _r: self.refresh())),
                    False, False, 0)
                acts.pack_start(button(_("Remove"), lambda m=mac: bg(lambda: c.bt("remove", m), lambda _r: self.refresh()),
                                       "destructive-action"), False, False, 0)
                rows.append((name, c.bt_subtitle(kind, conn, battery), acts))
            if rows:
                self.put(label(_("<b>Your devices</b>"), markup=True))
                self.put(card(rows))
            self.put(card([(_("Add device"), _("Put your device in pairing mode first"),
                            button(_("Search"), self.scan, "suggested-action"))]))
        self.put(card([(_("More Bluetooth settings"), None, spawn_button(_("Open"), "blueman-manager"))]))
        self.show_all_now()

    def scan(self):
        self.clear()
        self.put(Gtk.Spinner(active=True))
        self.note(_("Searching for devices (10 seconds)…"))
        self.show_all_now()
        bg(lambda: c.bt_scan(10), self.found)

    def found(self, res):
        self.clear()
        devs = [] if isinstance(res, Exception) else res
        if not devs:
            self.note(_("Nothing found. Make sure the device is in pairing mode and nearby."))
        else:
            self.put(card([(name, kind, button(_("Pair"), lambda m=mac, n=name: bg(
                lambda: c.bt_pair(m), lambda ok, n=n: (None if ok is True else self.win.error(
                    _('Could not pair with {n}. Put it in pairing mode and try again.').format(n=n)), self.refresh())),
                "suggested-action")) for mac, name, _c, kind, _p, _b in devs]))
        self.put(card([(_("Search again"), None, button(_("Search"), self.scan)),
                       (_("Back"), None, button(_("Back"), self.refresh))]))
        self.show_all_now()
