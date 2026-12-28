"""Control Center pages: Mouse & Touchpad, Keyboard, Printers & Scanners, Power (#200)"""
import shutil

import gi

gi.require_version("Gtk", "3.0")
from gi.repository import Gtk  # noqa: E402

from simpleos.i18n import _  # noqa: E402
from simpleos.gtkui import bg, button, card, debounce, label  # noqa: E402
from simpleos.run import run as cmd  # noqa: E402
from simpleos.cc.base import Page, spawn_button  # noqa: E402

c = None   # the simpleos-control-center program: its logic and lists (simpleos.cc.window.run() sets it)


class InputPage(Page):
    title = _("Mouse & Touchpad")

    def refresh(self):
        if not shutil.which("simpleos-input"):
            return self.build(None)
        self.load_then(c.input_status, self.build)

    def build(self, st):
        self.clear()
        if st is None:
            self.note(_("Mouse and touchpad settings are not available (simpleos-input missing)."))
            return self.show_all_now()
        if st.get("touchpad") != "yes" and st.get("mouse") != "yes":
            self.note(_("No mouse or touchpad found. Settings for a device appear here once it is connected."))
            return self.show_all_now()

        def speed_slider(key, cur):
            sc = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, -1, 1, 0.1)
            sc.set_value(float(cur or 0))
            sc.set_size_request(220, -1)
            sc.add_mark(0, Gtk.PositionType.BOTTOM, None)
            # dragging fires for every step: set the speed when the slider rests
            return debounce(sc, 150, lambda s: cmd("simpleos-input", "--set", key, f"{s.get_value():.1f}"))

        def switch(key, on):
            sw = Gtk.Switch(active=on == "on")
            sw.connect("notify::active", lambda s, _p: cmd("simpleos-input", "--set", key,
                                                           "on" if s.get_active() else "off"))
            return sw
        if st.get("touchpad") == "yes":
            self.put(label("<b>" + _("Touchpad") + "</b>", markup=True))
            self.put(card([(_("Tap to click"), _("Tap the touchpad instead of pressing it"), switch("tap", st.get("tap"))),
                           (_("Natural scrolling"), _("Content follows your fingers, like on a phone – turn off for "
                            "the Windows/classic direction"), switch("natural", st.get("natural"))),
                           (_("Pointer speed"), None, speed_slider("tspeed", st.get("tspeed")))]))
        if st.get("mouse") == "yes":
            self.put(label("<b>" + _("Mouse") + "</b>", markup=True))
            self.put(card([(_("Pointer speed"), None, speed_slider("mspeed", st.get("mspeed"))),
                           (_("Natural scrolling"), _("Scroll wheel in the opposite direction"),
                            switch("mnatural", st.get("mnatural")))]))
        self.note(_("Your settings are kept for every device you connect later."))
        self.show_all_now()

class PowerPage(Page):
    title = _("Power")

    def refresh(self):
        self.load_then(lambda: (c.battery_text(), c.power_settings(), c.power_profile()), self.build)

    def build(self, data):
        bat, pw, (cur, avail) = data
        self.clear()
        if bat:
            self.put(card([(_("Battery"), bat, None)]))
        off = Gtk.ComboBoxText()
        for minutes, text in c.SCREEN_OFF:
            off.append(str(minutes), text)
        cur_off = c.screen_off(pw)
        # another value (e.g. "simpleos-power --screen-off 20" in a terminal): as its own entry instead of an empty selection
        if not off.set_active_id(str(cur_off)):
            off.append(str(cur_off), _('{cur_off} minutes').format(cur_off=cur_off))
            off.set_active_id(str(cur_off))
        off.connect("changed", lambda c: cmd("simpleos-power", "--screen-off", c.get_active_id() or "10"))
        self.put(card([(_("Turn off the screen after"), _("When the computer is not used"), off)]))
        lock = Gtk.Switch(active=c.lock_idle(pw))
        lock.connect("notify::active", lambda sw, _p: cmd("simpleos-power", "--lock",
                                                          "on" if sw.get_active() else "off"))
        self.put(card([(_("Lock when the screen turns off"), _("Your password is asked when you come back"), lock)]))
        if cur != "unsupported":
            mode = Gtk.ComboBoxText()
            hints = {}
            for key, text, hint in c.PROFILES:
                if key in avail:
                    mode.append(key, text)
                    hints[key] = hint
            mode.set_active_id(cur)
            mode.connect("changed", self.set_profile)
            self.put(card([(_("Power mode"), hints.get(cur, ""), mode)]))
        limit = c.charge_limit(pw)
        if limit != "unsupported":
            prot = Gtk.Switch(active=limit == "on")
            prot.connect("notify::active", self.set_limit)
            self.put(card([(_("Battery protection"), _("Stop charging at about 80 % – the battery lasts longer "
                            "if the laptop is mostly plugged in"), prot)]))
        acts = Gtk.Box(spacing=6)
        for key, text, style in (("lock", _("Lock"), None), ("sleep", _("Sleep"), None),
                                 ("restart", _("Restart"), None), ("shutdown", _("Shut down"), "destructive-action")):
            acts.pack_start(button(text, lambda k=key: self.power(k), style), False, False, 0)
        self.put(card([(_("Power"), None, acts)]))
        self.show_all_now()

    def set_profile(self, combo):
        key = combo.get_active_id()
        if key and cmd("simpleos-power", "--profile", key).returncode != 0:
            self.win.error(_("The power mode could not be changed."))
        self.refresh()   # subtitle matching the profile

    def set_limit(self, sw, _p):
        want = "on" if sw.get_active() else "off"
        if cmd("simpleos-power", "--charge-limit", want).returncode != 0:
            self.win.error(_("Battery protection could not be changed."))
            self.refresh()

    def power(self, what):
        if what in ("restart", "shutdown"):
            d = Gtk.MessageDialog(transient_for=self.win, modal=True, message_type=Gtk.MessageType.QUESTION,
                                  buttons=Gtk.ButtonsType.OK_CANCEL,
                                  text=_("Restart now?") if what == "restart" else _("Shut down now?"))
            d.format_secondary_text(_("Save your work first."))
            ok = d.run() == Gtk.ResponseType.OK
            d.destroy()
            if not ok:
                return
        if not c.power_action(what):
            self.win.error(_("That did not work. Please try again."))


class KeyboardPage(Page):
    title = _("Keyboard")

    def refresh(self):
        self.load_then(lambda: (c.keyboard_current(), c.keyboard_layouts()), self.build)

    def build(self, data):
        cur, layouts = data
        self.clear()
        kb = Gtk.ComboBoxText()
        for key, name in layouts:
            kb.append(key, name)
        if not kb.set_active_id(cur):
            kb.append(cur, cur.replace(":", " – ") or _("Unknown"))
            kb.set_active_id(cur)
        kb.connect("changed", lambda combo: combo.get_active_id() and bg(
            # with an encrypted disk it makes a new initramfs and waits for a running update first
            lambda lay=combo.get_active_id(): cmd("simpleos-keyboard-setup", "--set", lay, timeout=900), lambda _r: None))
        self.put(card([(_("Keyboard layout"), _("Applies right away – also on the login screen"), kb)]))
        self.put(card([(_("Keyboard shortcuts"), _("Super+H shows them at any time"),
                        spawn_button(_("Show"), "simpleos-help"))]))
        self.show_all_now()

class PrintersPage(Page):
    title = _("Printers & Scanners")

    def refresh(self):
        self.clear()
        self.put(card([(_("Printers"), _("Most printers on your network or USB are found automatically"),
                        spawn_button(_("Open"), "system-config-printer")),
                       (_("Scan a document"), _("Scanners and printers with a scanner"),
                        spawn_button(_("Scan"), "simple-scan"))]))
        self.show_all_now()
