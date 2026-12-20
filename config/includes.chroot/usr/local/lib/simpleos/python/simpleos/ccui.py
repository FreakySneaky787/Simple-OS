"""Control Center – the window: pages, dialogs, the main window and the application (GTK).

Moved out of main() of bin/simpleos-control-center (#200), where all of it was defined as closures two indent levels
deep – nothing could be imported, tested or moved. The logic – tool calls, settings files, lists, no GTK – stays in
the program; this module reaches it as `c` (set by run()), so the verify hook can still load the program without GTK
and replace its functions one by one. Imported only by the program's main() (GTK and a display from here on)."""
import os
import shutil
import subprocess
import sys
import threading
from pathlib import Path

import gi

gi.require_version("Gtk", "3.0")
from gi.repository import Gio, GLib, Gtk  # noqa: E402

from simpleos.i18n import _  # noqa: E402
from simpleos.live import is_live as live_session  # noqa: E402
from simpleos.log import log_path  # noqa: E402
from simpleos.os_release import version as os_version  # noqa: E402
from simpleos import network  # noqa: E402
from simpleos import progress  # noqa: E402
from simpleos.run import run as cmd  # noqa: E402

c = None   # the simpleos-control-center program: its logic and lists (run() sets it)
selftest = os.environ.get("SIMPLEOS_CC_SELFTEST") == "1"
errors = []   # the self-test's exceptions


def page_texts(widget, out=None):
    """What a page shows (#259): the texts of its labels and buttons and the entries of its choosers, in tree order –
    the self-test writes them down, and the verify hook checks what the person sees instead of lines of this code.
    A button that starts a program (spawn_button) also gives the command: ("button", label, "cmd arg …")"""
    out = [] if out is None else out
    if isinstance(widget, Gtk.Button) and getattr(widget, "simpleos_cmd", None):
        out.append(("button", widget.get_label() or "", " ".join(widget.simpleos_cmd)))
    if isinstance(widget, Gtk.ComboBox):   # ComboBoxText too: the text is column 0
        for row in widget.get_model() or []:
            if isinstance(row[0], str) and row[0]:
                out.append(("choice", row[0], ""))
        return out
    if isinstance(widget, Gtk.Label):
        if widget.get_text():
            out.append(("text", widget.get_text(), ""))
        return out
    if isinstance(widget, Gtk.Switch):
        out.append(("switch", "on" if widget.get_active() else "off", ""))
    elif isinstance(widget, Gtk.Scale):
        out.append(("slider", "", ""))
    if isinstance(widget, Gtk.Container):
        for child in widget.get_children():
            page_texts(child, out)
    return out


def act_pages(win):
    """SIMPLEOS_CC_SELFTEST_ACT=1: flip every switch of every page once, the way a click does – the verify hook's
    dummies write down which tools that runs (#259). Dialogs answer "Cancel" by themselves (no one is there to click)."""
    Gtk.Dialog.run = lambda self: Gtk.ResponseType.CANCEL

    def switches(widget):
        if isinstance(widget, Gtk.Switch):
            yield widget
        elif isinstance(widget, Gtk.Container):
            for child in widget.get_children():
                yield from switches(child)
    for page in win.pages.values():
        for sw in list(switches(page)):
            if sw.get_sensitive():
                sw.set_active(not sw.get_active())


def dump_pages(win, path):
    """SIMPLEOS_CC_SELFTEST_DUMP: "PAGE<TAB>KIND<TAB>TEXT<TAB>COMMAND" per line, every page (#259)"""
    with open(path, "w") as f:
        for key, page in win.pages.items():
            for kind, text, command in page_texts(page):
                f.write(f"{key}\t{kind}\t{text.replace(chr(10), ' ')}\t{command}\n")


def bg(work, done):
    """work() in the background, then done(result) in the GTK thread."""
    def run():
        try:
            res = work()
        except Exception as err:  # never let the window crash
            res = err
        GLib.idle_add(lambda: (done(res), False)[1])
    threading.Thread(target=run, daemon=True).start()

def label(text, markup=False, dim=False, wrap=True, xalign=0.0):
    lab = Gtk.Label(xalign=xalign)
    lab.set_line_wrap(wrap)
    if markup:
        lab.set_markup(text)
    else:
        lab.set_text(text)
    if dim:
        lab.get_style_context().add_class("dim-label")
    return lab

def card(rows):
    """Framed list: rows = [(title, subtitle|None, widget|None)]"""
    box = Gtk.ListBox(selection_mode=Gtk.SelectionMode.NONE)
    box.get_style_context().add_class("frame")
    for title, sub, widget in rows:
        row = Gtk.Box(spacing=12, margin=10)
        texts = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        texts.pack_start(label(title), False, False, 0)
        if sub:
            texts.pack_start(label(sub, dim=True), False, False, 0)
        row.pack_start(texts, True, True, 0)
        if widget:
            widget.set_valign(Gtk.Align.CENTER)
            row.pack_end(widget, False, False, 0)
        box.add(row)
    return box

def button(text, cb, style=None):
    b = Gtk.Button(label=text)
    b.connect("clicked", lambda *_: cb())
    if style:
        b.get_style_context().add_class(style)
    return b

def spawn_button(text, *cmd, style=None):
    """A button that starts a program (c.spawn); it keeps the command, so the self-test's page list says what each
    button starts (#259) – the verify hook checks that instead of lines of this code"""
    b = button(text, lambda: c.spawn(*cmd), style)
    b.simpleos_cmd = cmd
    return b

class Page(Gtk.ScrolledWindow):
    title = ""

    def __init__(self, win):
        super().__init__(hscrollbar_policy=Gtk.PolicyType.NEVER)
        self.win = win
        self.box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14, margin=24)
        Gtk.ScrolledWindow.add(self, self.box)

    def clear(self):
        for child in self.box.get_children():
            self.box.remove(child)
        self.box.pack_start(label(f"<span size='x-large' weight='bold'>{GLib.markup_escape_text(self.title)}</span>", markup=True),
                            False, False, 0)

    def put(self, widget):
        self.box.pack_start(widget, False, False, 0)

    def note(self, text):
        self.put(label(text, dim=True))

    def refresh(self):
        pass

    def load_then(self, load, build):
        """load() – the tool calls – in the background, then build(data) in the GTK thread (#201: they ran in
        refresh() and froze the window for 100–400 ms per click on old hardware). The page keeps what it shows
        until the data is there (no flicker after a change); an older answer is dropped when a newer refresh
        is on its way; an error goes to the error hook as before."""
        self._seq = seq = getattr(self, "_seq", 0) + 1

        def done(res):
            if seq != self._seq:
                return
            if isinstance(res, Exception):
                raise res
            build(res)
        bg(load, done)

    def show_all_now(self):
        self.box.show_all()

class SoundPage(Page):
    title = _("Sound")

    def refresh(self):
        if not shutil.which("pactl"):
            return self.build(None)
        self.load_then(lambda: (c.volume(), c.muted(), c.outputs(), c.volume("source")), self.build)

    def build(self, data):
        self.clear()
        if data is None:
            self.note(_("Sound control is not available (pactl missing)."))
            return self.show_all_now()
        cur_vol, cur_muted, outs, cur_mic = data
        vol = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 5)
        vol.set_value(cur_vol)
        vol.set_size_request(260, -1)
        mute = Gtk.Switch(active=cur_muted)
        mute.connect("notify::active", lambda s, _p: c.set_mute(s.get_active()))

        # dragging fires "value-changed" for every step and set_volume runs pactl: apply only when the slider rests
        # for a moment (otherwise the window stutters)
        pend = {}

        def debounced(widget, kind, after=None):
            def fire():
                pend.pop(kind, None)
                c.set_volume(widget.get_value(), kind)
                if after:
                    after()
                return False
            if kind in pend:
                GLib.source_remove(pend[kind])
            pend[kind] = GLib.timeout_add(150, fire)

        def unmuted():                         # set_volume unmuted the output -> update the switch
            if mute.get_active():
                mute.set_active(False)
        vol.connect("value-changed", lambda s: debounced(s, "sink", unmuted))
        combo = Gtk.ComboBoxText()
        for i, (sink, port, lab, active) in enumerate(outs):
            combo.append(str(i), lab)
            if active:
                combo.set_active_id(str(i))

        def changed(c):
            if c.get_active_id() is not None:
                sink, port, _l, _a = outs[int(c.get_active_id())]
                c.switch_output(sink, port)
        combo.connect("changed", changed)
        mic = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 5)
        mic.set_value(cur_mic)
        mic.set_size_request(260, -1)
        mic.connect("value-changed", lambda s: debounced(s, "source"))
        self.put(card([(_("Volume"), None, vol), (_("Mute"), None, mute),
                       (_("Output"), _("Speakers, headphones, HDMI, Bluetooth") if outs else _("No sound output found"),
                        combo if outs else None)]))
        self.put(card([(_("Microphone"), None, mic)]))
        self.put(card([(_("Advanced Audio Settings"), _("Per-app volume, inputs, profiles"),
                        spawn_button(_("Open"), "pavucontrol"))]))
        self.show_all_now()

class DisplayPage(Page):
    title = _("Display")

    def refresh(self):
        self.load_then(lambda: (c.scale_status(), c.screens(), c.brightness_get(), c.nightlight_status()), self.build)

    def build(self, data):
        st, scr, level, (mode, temp) = data
        self.clear()
        # Scale (#41): bigger text, taskbar, menus and pointer on screens with many pixels
        if st.get("setting"):
            sc = Gtk.ComboBoxText()
            sc.append("auto", _('Automatic ({percent} %)').format(percent=st.get('recommended', '100')))
            for key, text in c.SCALES:
                sc.append(key, text)
            sc.set_active_id(st["setting"])
            sc.connect("changed", lambda c: self.set_scale(c.get_active_id(), st["setting"]))
            self.put(card([(_("Scale"), _("Size of text, taskbar, menus and the mouse pointer"), sc)]))
        self.scr = scr
        if not scr:
            self.note(_("No display found (xrandr missing or not running in a desktop session)."))
        for s in scr:
            res = Gtk.ComboBoxText()
            for m, _r in s["modes"]:
                res.append(m, m)
            res.set_active_id(s["mode"] or None)
            rate = Gtk.ComboBoxText()

            def fill_rates(_c=None, s=s, res=res, rate=rate):
                rate.remove_all()
                rates = dict(s["modes"]).get(res.get_active_id() or "", [])   # one per whole Hz (simpleos-display)
                for r in rates:
                    rate.append(r, c.hz(r))
                rate.set_active_id(s["rate"] if s["rate"] in rates else (rates[0] if rates else None))
            fill_rates()
            res.connect("changed", fill_rates)

            def apply(s=s, res=res, rate=rate):
                args = ["--output", s["name"], "--mode", res.get_active_id() or s["mode"]]
                if rate.get_active_id():
                    args += ["--rate", rate.get_active_id()]
                self.apply(args)
            state = (_("Main · ") if s["primary"] and len(scr) > 1 else "") + (s["mode"] or _("Off"))
            self.put(label(f"<b>{GLib.markup_escape_text(s['label'])}</b>  "
                           f"<span alpha='55%'>{state}</span>", markup=True))
            self.put(card([(_("Resolution"), None, res), (_("Refresh rate"), None, rate),
                           ("", None, button(_("Apply"), apply, "suggested-action"))]))
        if len(scr) > 1:
            main = next((s for s in scr if s["primary"]), scr[0])
            lay = Gtk.ComboBoxText()
            for key, text in (("right", _("Extend right")), ("left", _("Extend left")), ("dup", _("Duplicate")),
                              ("only", _('Only {screen}').format(screen=main["label"]))):
                lay.append(key, text)
            lay.set_active_id("right")
            self.put(card([(_("Multiple displays"), _("Like Windows+P"),
                            lay), ("", None, button(_("Apply"), lambda: self.apply(
                                c.layout_args(main["name"], lay.get_active_id() or "right")), "suggested-action"))]))
        # Brightness of the built-in screen (not every keyboard has brightness keys)
        if level is not None:
            bright = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 5, 100, 5)
            bright.set_value(level)
            bright.set_size_request(220, -1)
            bpending = [None]

            def apply_brightness():
                bpending[0] = None
                cmd("simpleos-osd", "brightness", "set", str(int(bright.get_value())))
                return False

            def bright_changed(_s):
                if bpending[0]:
                    GLib.source_remove(bpending[0])
                bpending[0] = GLib.timeout_add(150, apply_brightness)
            bright.connect("value-changed", bright_changed)
            self.put(label("<b>" + _("Brightness") + "</b>", markup=True))
            self.put(card([(_("Screen brightness"), _("The brightness keys do the same"), bright)]))
        # Night light
        nl = Gtk.ComboBoxText()
        for key, text in (("off", _("Off")), ("on", _("On")), ("auto", _("Automatic (20:00–07:00)"))):
            nl.append(key, text)
        nl.set_active_id(mode)
        nl.connect("changed", lambda c: cmd("simpleos-nightlight", f"--{c.get_active_id()}", timeout=20))
        warm = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 3000, 6000, 250)
        warm.set_inverted(True)
        warm.set_value(temp)
        warm.set_size_request(220, -1)
        # every change (mouse, keyboard, mouse wheel) – slightly delayed so dragging does not apply every intermediate value
        pending = [None]

        def apply_warmth():
            pending[0] = None
            cmd("simpleos-nightlight", "--temp", str(int(warm.get_value())), timeout=20)
            return False

        def warm_changed(_s):
            if pending[0]:
                GLib.source_remove(pending[0])
            pending[0] = GLib.timeout_add(400, apply_warmth)
        warm.connect("value-changed", warm_changed)
        self.put(label(_("<b>Night light</b>"), markup=True))
        self.put(card([(_("Night light"), _("Warmer colors in the evening"), nl),
                       (_("Warmth"), _("Right = warmer"), warm)]))
        self.put(card([(_("Advanced Display Settings"), _("Drag screens into place"),
                        button(_("Open"), lambda: c.spawn("arandr") or c.spawn("lxrandr")))]))
        self.show_all_now()

    def apply(self, args):
        # "before" with xrandr --current (#201: Apply probed every connector with xrandr --query three times – slow on
        # old Intel graphics); so is the state saved after "Keep changes"
        before = c.snapshot()
        if not args or cmd("xrandr", *args).returncode != 0:
            self.win.error(_("This display setting is not supported."))
            return
        dialog = Gtk.MessageDialog(transient_for=self.win, modal=True, message_type=Gtk.MessageType.QUESTION,
                                   text=_("Keep these display settings?"))
        dialog.add_buttons(_("Revert"), Gtk.ResponseType.CANCEL, _("Keep changes"), Gtk.ResponseType.OK)
        left = [15]

        def tick():
            left[0] -= 1
            if left[0] <= 0:
                dialog.response(Gtk.ResponseType.CANCEL)
                return False
            dialog.format_secondary_text(_('Reverting in {seconds} seconds…').format(seconds=left[0]))
            return True
        dialog.format_secondary_text(_("Reverting in 15 seconds…"))
        timer = GLib.timeout_add_seconds(1, tick)
        resp = dialog.run()
        GLib.source_remove(timer) if left[0] > 0 else None
        dialog.destroy()
        c.display_applied(resp == Gtk.ResponseType.OK, before)
        self.refresh()

    def set_scale(self, value, current):
        if not value or value == current:
            return

        def done(res):
            self.refresh()
            if getattr(res, "returncode", 1) != 0:
                return self.win.error(_("The scale could not be changed."))
            d = Gtk.MessageDialog(transient_for=self.win, modal=True, message_type=Gtk.MessageType.INFO,
                                  text=_("The scale has changed"))
            d.format_secondary_text(_("Apps that are open, like Firefox or the Terminal, use the new size after you "
                                    "close and open them again. Signing out applies it everywhere."))
            d.add_buttons("OK", Gtk.ResponseType.CANCEL, _("Sign out"), Gtk.ResponseType.OK)
            if d.run() == Gtk.ResponseType.OK:
                c.spawn("openbox", "--exit")
            d.destroy()
        bg(lambda: cmd("simpleos-scale", "--set", value, timeout=60), done)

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
                acts.pack_start(button(_("Disconnect") if conn else _("Connect"), lambda m=mac, c=conn: bg(
                    lambda: c.bt("disconnect" if c else "connect", m, timeout=30), lambda _r: self.refresh())),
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

class AppearancePage(Page):
    title = _("Appearance")

    def refresh(self):
        self.load_then(lambda: (c.theme_state(), c.wallpaper_schedule()), self.build)

    def build(self, data):
        (mode, accent), sched = data
        self.clear()
        dark = Gtk.ComboBoxText()
        dark.append("dark", _("Dark"))
        dark.append("light", _("Light"))
        dark.set_active_id(mode)
        acc = Gtk.ComboBoxText()
        names = {"blue": _("Blue"), "mauve": _("Mauve"), "pink": _("Pink"), "green": _("Green"),
                 "peach": _("Peach"), "teal": _("Teal")}
        for a in c.ACCENTS:
            acc.append(a, names.get(a, a.capitalize()))     # in the system language, like the Setup Wizard
        acc.set_active_id(accent)

        def apply_theme(*_):
            # read the choices here, in the GTK thread – not inside the background job
            mode_now, accent_now = dark.get_active_id() or "dark", acc.get_active_id() or "blue"
            bg(lambda: cmd("simpleos-theme", "--mode", mode_now, "--accent", accent_now, timeout=60),
               lambda _r: None)
        dark.connect("changed", apply_theme)
        acc.connect("changed", apply_theme)
        self.put(card([(_("Apps"), _("Dark or light windows"), dark),
                       (_("Accent color"), _("Menus, taskbar, window borders"), acc)]))
        chooser = Gtk.FileChooserButton(title=_("Choose a picture"), action=Gtk.FileChooserAction.OPEN)
        filt = Gtk.FileFilter()
        filt.set_name(_("Pictures"))
        filt.add_mime_type("image/*")
        chooser.add_filter(filt)
        wp = c.current_wallpaper()
        if wp and os.path.exists(wp):
            chooser.set_filename(wp)
        pics = Path(GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_PICTURES) or Path.home() / "Pictures")
        if pics.is_dir():
            chooser.set_current_folder(str(pics))
        chooser.connect("file-set", lambda c: cmd("simpleos-wallpaper", c.get_filename() or "", timeout=20))
        self.put(card([(_("Wallpaper"), _("Or right-click a picture in Files → Set as Wallpaper"), chooser),
                       (_("Default wallpaper"), None,
                        button(_("Restore"), lambda: (cmd("simpleos-wallpaper", "--default"), self.refresh())))]))
        dyn = Gtk.Switch(active=c.dynamic_wallpaper_on(sched))
        dyn.connect("notify::active", lambda s, _p: bg(
            lambda on=s.get_active(): cmd("simpleos-wallpaper-schedule", "--on" if on else "--off", timeout=30),
            lambda _r: None))
        follow = Gtk.Switch(active=c.dynamic_theme_on(sched))
        follow.connect("notify::active", lambda s, _p: bg(
            lambda on=s.get_active(): cmd("simpleos-wallpaper-schedule", "--theme", "on" if on else "off", timeout=60),
            lambda _r: self.refresh()))
        self.put(card([(_("Dynamic wallpaper (day/night)"),
                        _("Light during the day, dark in the evening and whenever night light is on"), dyn),
                       (_("Switch light/dark mode with it"), _("Apps, menus and taskbar follow the wallpaper"), follow)]))
        self.put(card([(_("Taskbar"), _("Position, size, style"),
                        spawn_button(_("Open"), "simpleos-taskbar-select"))]))
        self.show_all_now()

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
        pend = {}

        def speed_slider(key, cur):
            sc = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, -1, 1, 0.1)
            sc.set_value(float(cur or 0))
            sc.set_size_request(220, -1)
            sc.add_mark(0, Gtk.PositionType.BOTTOM, None)

            def fire():
                pend.pop(key, None)
                cmd("simpleos-input", "--set", key, f"{sc.get_value():.1f}")
                return False

            def moved(_s):   # dragging fires for every step: set the speed when the slider rests
                if key in pend:
                    GLib.source_remove(pend[key])
                pend[key] = GLib.timeout_add(150, fire)
            sc.connect("value-changed", moved)
            return sc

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

class NotificationsPage(Page):
    title = _("Notifications")

    def refresh(self):
        self.load_then(lambda: (c.dnd_on(), c.dnd_no_effects()), self.build)

    def build(self, data):
        on, no_effects = data
        self.clear()
        dnd = Gtk.Switch(active=on)
        dnd.connect("notify::active", lambda s, _p: bg(
            lambda on=s.get_active(): cmd("simpleos-dnd", "--on" if on else "--off", timeout=30), lambda _r: None))
        quiet = Gtk.Switch(active=no_effects)
        quiet.connect("notify::active", lambda s, _p: cmd("simpleos-dnd", "--no-effects",
                                                          "on" if s.get_active() else "off"))
        self.put(card([(_("Do Not Disturb"), _("Pause notifications until you turn it off"), dnd),
                       (_("Also turn off window effects"), _("No shadows or transparency while it is on"), quiet)]))
        self.note(_('While Do Not Disturb is on, the taskbar shows a crossed-out bell – click it to turn Do Not '
                    'Disturb off again.'))
        self.show_all_now()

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
            lambda lay=combo.get_active_id(): cmd("simpleos-keyboard-setup", "--set", lay, timeout=120), lambda _r: None))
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

class AppsPage(Page):
    title = _("Apps")

    def refresh(self):
        self.clear()
        self.put(Gtk.Spinner(active=True))
        self.show_all_now()
        bg(lambda: (c.installed_apps(), c.startup_apps()), self.show)

    def show(self, res):
        self.clear()
        if isinstance(res, Exception):
            self.note(_('The apps could not be read: {res}').format(res=res))
            return self.show_all_now()
        apps, startup = res
        self.put(label(_("<b>Default apps</b>"), markup=True))
        self.note(_("Which app opens a file when you double-click it, or a link."))
        rows = []
        for group in c.DEFAULT_APPS:
            key, title, sub, main, _prefix = group
            cands = c.candidates(group, apps)
            cur = c.current_default(main, apps)
            if not cands:
                rows.append((title, _("No app installed for this yet"),
                             spawn_button(_("Get one…"), "simpleos-software-center")))
            else:
                combo = Gtk.ComboBoxText()
                for i, name in cands:
                    combo.append(i, name)
                if cur and not combo.set_active_id(cur):
                    combo.append(cur, apps.get(cur, {}).get("Name") or cur[:-8])
                    combo.set_active_id(cur)
                elif not cur and len(cands) == 1:
                    combo.set_active(0)   # nothing chosen, but the only app that can open it is the one used
                elif not cur:             # several and nothing chosen (two office suites): not an empty field
                    combo.prepend(c.CHOOSE, _("Choose an app…"))
                    combo.set_active(0)
                combo.connect("changed", lambda c, g=group: self.picked(c, g, apps))
                rows.append((title, sub, combo))
            if key == "browser":
                rows.append((_("More browsers"), _("Install Chromium or Mullvad Browser"),
                             spawn_button(_("Choose…"), "simpleos-browser-select")))
        self.put(card(rows))
        self.put(label(_("<b>Startup apps</b>"), markup=True))
        self.note(_("Apps that start by themselves when you sign in. Fewer startup apps = a faster start."))
        rows = []
        for i, name, comment, on, own in startup:
            sw = Gtk.Switch(active=on)
            sw.connect("notify::active", lambda s, _p, i=i: c.set_startup(i, s.get_active()) or
                       self.win.error(_("This could not be changed.")))
            if own:
                box = Gtk.Box(spacing=6)
                box.pack_start(sw, False, False, 0)
                box.pack_start(button(_("Remove"), lambda i=i: (c.remove_startup(i), self.refresh())), False, False, 0)
                sw = box
            rows.append((name, comment or None, sw))
        if not rows:
            rows.append((_("No startup apps"), _("Apps like Steam or Discord add themselves here when you allow it"), None))
        rows.append((_("Add an app"), _("Start an app every time you sign in"), button(_("Add…"), lambda: self.add(apps))))
        self.put(card(rows))
        self.note(_("Changes count from the next sign-in."))
        self.show_all_now()

    def picked(self, combo, group, apps):
        app_id = combo.get_active_id()
        if not app_id or app_id == c.CHOOSE:
            return
        if combo.get_model()[0][1] == c.CHOOSE:   # chosen now: the placeholder goes (picking it again would do nothing)
            combo.remove(0)
        if not c.set_default(group, app_id, apps):
            self.win.error(_("The default app could not be changed."))

    def add(self, apps):
        d = Gtk.Dialog(title=_("Add a startup app"), transient_for=self.win, modal=True)
        d.add_buttons(_("Cancel"), Gtk.ResponseType.CANCEL, _("Add"), Gtk.ResponseType.OK)
        d.set_default_response(Gtk.ResponseType.OK)
        d.set_default_size(360, -1)
        combo = Gtk.ComboBoxText()
        shown = sorted(((i, e.get("Name") or i[:-8]) for i, e in apps.items()
                        if not c._true(e, "NoDisplay") and e.get("Exec")), key=lambda x: x[1].lower())
        for i, name in shown:
            combo.append(i, name)
        combo.set_active(0)
        box = d.get_content_area()
        box.set_spacing(8)
        box.set_border_width(12)
        box.add(label(_("Which app should start when you sign in?")))
        box.add(combo)
        d.show_all()
        ok = d.run() == Gtk.ResponseType.OK
        app_id = combo.get_active_id()
        d.destroy()
        if ok and app_id:
            if not c.add_startup(app_id, apps):
                self.win.error(_("The app could not be added."))
            self.refresh()

class DateTimePage(Page):
    title = _("Date & Time")

    def refresh(self):
        self.load_then(lambda: (c.clock_show(), c.windows_present()), self.build)

    def build(self, data):
        clock, windows = data
        self.clear()
        tz, ntp, can_ntp, synced = c.clock_info(clock)
        auto = Gtk.Switch(active=ntp)
        auto.set_sensitive(can_ntp and bool(tz))
        auto.connect("notify::active", self.set_ntp)
        state = _("Clock synchronized") if ntp and synced else (_("Waiting for the internet…") if ntp else _("Set by hand"))
        self.put(card([(_("Set the time automatically"), _('From the internet · {state}').format(state=state) if can_ntp else
                        _("Not available on this system"), auto),
                       (_("Time zone"), tz.replace("_", " ") if tz else _("Unknown"),
                        button(_("Change…"), lambda: self.choose_timezone(tz)))]))
        if windows:
            win = Gtk.Switch(active=c.local_rtc(clock))
            win.connect("notify::active", self.set_local_rtc)
            self.put(label(_("<b>Windows on this computer</b>"), markup=True))
            self.put(card([(_("Keep the clock like Windows does"), _("Turn this on if the time is off by an hour or "
                            "more after you used Windows (Windows keeps the computer's clock in local time)"), win)]))
            self.note(_("Can't open or change your files on the Windows drive? Windows was not shut down completely. "
                      "In Windows: Control Panel → Power Options → \"Choose what the power buttons do\" → switch off "
                      "\"Turn on fast startup\", then shut Windows down once."))
        self.show_all_now()

    def set_local_rtc(self, sw, _p):
        want = sw.get_active()
        if want == c.local_rtc():
            return
        sw.set_sensitive(False)

        def done(res):
            if c.local_rtc() != want and not c.timedatectl_cancelled(res):
                self.win.error(_("The setting could not be changed."))
            self.refresh()
        # the clock is written in the new mode from the current (correct) system time
        bg(lambda: cmd("timedatectl", "set-local-rtc", "true" if want else "false", timeout=120), done)

    def set_ntp(self, sw, _p):
        want = sw.get_active()
        if want == c.clock_info()[1]:
            return
        sw.set_sensitive(False)

        def done(res):
            # Only the new state counts; password dialog cancelled ("Access denied") -> back silently
            if c.clock_info()[1] != want and not c.timedatectl_cancelled(res):
                self.win.error(_("The setting could not be changed."))
            self.refresh()
        bg(lambda: cmd("timedatectl", "set-ntp", "true" if want else "false", timeout=120), done)

    def choose_timezone(self, current):
        zones = c.timezones()
        if not zones:
            return self.win.error(_("The list of time zones is not available."))
        by = {}
        for z in zones:
            by.setdefault(z.partition("/")[0], []).append(z)
        d = Gtk.Dialog(title=_("Time zone"), transient_for=self.win, modal=True)
        d.add_buttons(_("Cancel"), Gtk.ResponseType.CANCEL, _("Set"), Gtk.ResponseType.OK)
        d.set_default_response(Gtk.ResponseType.OK)
        d.set_default_size(340, -1)   # at its natural width the title was cut to "T… ne"
        region, city = Gtk.ComboBoxText(), Gtk.ComboBoxText()
        for r in by:
            region.append(r, r.replace("_", " "))

        def fill(_c=None):
            city.remove_all()
            for z in by.get(region.get_active_id() or "", []):
                city.append(z, z.partition("/")[2].replace("_", " ") or z)
            city.set_active(0)
        region.connect("changed", fill)
        region.set_active_id(current.partition("/")[0] if current.partition("/")[0] in by else next(iter(by)))
        fill()
        city.set_active_id(current)
        box = d.get_content_area()
        box.set_spacing(8)
        box.set_border_width(12)
        box.add(label(_("Where are you?")))
        box.add(region)
        box.add(city)
        d.show_all()
        ok = d.run() == Gtk.ResponseType.OK
        zone = city.get_active_id()
        d.destroy()
        if not ok or not zone or zone == current:
            return

        def done(res):
            if c.clock_info()[0] != zone and not c.timedatectl_cancelled(res):
                self.win.error(_("The time zone could not be changed."))
            self.refresh()
        bg(lambda: cmd("timedatectl", "set-timezone", zone, timeout=120), done)

class LanguagePage(Page):
    title = _("Language & Region")
    names = {}

    def refresh(self):
        self.clear()
        self.put(Gtk.Spinner(active=True))
        self.show_all_now()
        bg(lambda: (c.locales(), c.system_locale(), c.format_example(c.system_locale()[1]), live_session()), self.show)

    def name(self, loc):
        lang, region = self.names.get(loc) or next((v for k, v in self.names.items()
                                                    if c.locale_key(k) == c.locale_key(loc)), (loc, ""))
        return f"{lang} ({region})" if region else lang

    def show(self, res):
        self.clear()
        if isinstance(res, Exception):
            self.note(_('The languages could not be read: {res}').format(res=res))
            return self.show_all_now()
        self.names, (lang, fmt), example, live = res
        same = c.locale_key(fmt) == c.locale_key(lang)
        rows = [(_("Language"), _('{language} · menus and messages of the apps').format(language=self.name(lang)),
                 button(_("Change…"), lambda: self.choose(False, lang, fmt))),
                (_("Formats"), _("Dates, numbers and currency · ") + (_("same as the language") if same else self.name(fmt)),
                 button(_("Change…"), lambda: self.choose(True, lang, fmt)))]
        if example:
            rows.append((_("Example"), example, None))
        self.put(card(rows))
        self.note(_("Applies after you sign out and back in. When the computer is online, spell checking and the "
                  "languages for Firefox and LibreOffice are installed with it."))
        self.note(_("Simple OS's own windows, like this one, follow the language too (German and French so far; "
                    "other languages fall back to English)."))
        if live:
            self.note(_("Live Mode: the change lasts until the computer shuts down."))
        self.put(card([(_("Keyboard layout"), _("Set separately, on the Keyboard page"),
                        button(_("Open"), lambda: self.win.open("keyboard")))]))
        self.show_all_now()

    def choose(self, formats, lang, fmt):
        if not self.names:
            return self.win.error(_("The list of languages is not available."))
        by = {}
        for loc, (lg, region) in sorted(self.names.items(), key=lambda kv: (kv[1][0], kv[1][1])):
            by.setdefault(lg, []).append((loc, region))
        current = fmt if formats else lang
        cur = next((k for k in self.names if c.locale_key(k) == c.locale_key(current)), current)
        d = Gtk.Dialog(title=_("Formats") if formats else _("Language"), transient_for=self.win, modal=True)
        d.add_buttons(_("Cancel"), Gtk.ResponseType.CANCEL, _("Change"), Gtk.ResponseType.OK)
        d.set_default_response(Gtk.ResponseType.OK)
        d.set_default_size(360, -1)
        language, region = Gtk.ComboBoxText(), Gtk.ComboBoxText()
        for lg in by:
            language.append(lg, lg)

        def fill(_c=None):
            region.remove_all()
            for loc, rg in by.get(language.get_active_id() or "", []):
                region.append(loc, rg or loc)
            region.set_active(0)
        language.connect("changed", fill)
        language.set_active_id(self.names.get(cur, (next(iter(by)),))[0])
        fill()
        region.set_active_id(cur)
        box = d.get_content_area()
        box.set_spacing(8)
        box.set_border_width(12)
        same = Gtk.CheckButton(label=_("Same as the language"), active=c.locale_key(fmt) == c.locale_key(lang))
        if formats:
            box.add(label(_("Show dates, numbers and currency like in …")))
            box.add(same)
            same.connect("toggled", lambda b: (language.set_sensitive(not b.get_active()),
                                               region.set_sensitive(not b.get_active())))
            same.toggled()
        else:
            box.add(label(_("Which language should the apps use?")))
        box.add(language)
        box.add(region)
        d.show_all()
        ok = d.run() == Gtk.ResponseType.OK
        chosen, keep = region.get_active_id(), same.get_active()
        d.destroy()
        if not ok or not chosen:
            return
        if formats:
            new_lang, new_fmt = lang, lang if keep else chosen
        else:
            new_lang = chosen
            new_fmt = chosen if c.locale_key(fmt) == c.locale_key(lang) else fmt
        if (c.locale_key(new_lang), c.locale_key(new_fmt)) != (c.locale_key(lang), c.locale_key(fmt)):
            self.apply(new_lang, new_fmt, "formats" if formats else "language")

    def apply(self, lang, fmt, what):
        self.clear()
        box = Gtk.Box(spacing=10)
        box.pack_start(Gtk.Spinner(active=True), False, False, 0)
        box.pack_start(label(_("Changing the language…")), False, False, 0)
        self.put(box)
        self.show_all_now()
        args = c.locale_args(lang, fmt, self.names)

        def work():
            log = log_path("simpleos-language")
            log.parent.mkdir(parents=True, exist_ok=True)
            with open(log, "a") as fl:
                return progress.run(["pkexec", c.HELPER, *args], _("Changing the language"), _("Language changed"),
                                    hint=_("Sign out to use it"), app=_("Control Center"),
                                    icon="preferences-desktop-locale", stderr=fl, prefix="simpleos-language.")

        def done(rc):
            self.refresh()
            if rc in (126, 127):          # password dialog cancelled: nothing changed
                return
            if rc != 0:
                return self.win.error(_("The language could not be changed. Details: ~/.cache/simpleos-language.log"))
            d = Gtk.MessageDialog(transient_for=self.win, modal=True, message_type=Gtk.MessageType.QUESTION,
                                  text=_("Sign out now to use the new formats?") if what == "formats" else
                                  _("Sign out now to use the new language?"))
            d.format_secondary_text(_("Save your work first – open apps will close."))
            d.add_buttons(_("Later"), Gtk.ResponseType.CANCEL, _("Sign out"), Gtk.ResponseType.OK)
            if d.run() == Gtk.ResponseType.OK:
                c.spawn("openbox", "--exit")
            d.destroy()
        bg(work, done)

class StoragePage(Page):
    title = _("Storage & Backups")

    def refresh(self):
        self.clear()
        used, total = c.disk_usage("/")
        bar = Gtk.LevelBar(min_value=0, max_value=1, value=(used / total) if total else 0)
        bar.set_size_request(240, 10)
        self.put(card([(_("System disk"), _('{free} free of {total}').format(free=c.human(total - used), total=c.human(total)), bar),
                       (_("Free up space"), _("Package cache, unused apps, old logs, thumbnails"),
                        spawn_button(_("Clean up"), "simpleos-cleaner", style="suggested-action")),
                       (_("Disks & USB sticks"), _("Format a USB stick, write an ISO image, check disk health"),
                        spawn_button(_("Open"), "gnome-disks"))]))
        self.put(label("<b>" + _("Backups") + "</b>", markup=True))
        if live_session():
            self.note(_("Backups can only be created on an installed system."))
        else:
            self.put(card([(_("Restore points"), _("Undo system changes – your personal files are not touched"),
                            spawn_button(_("Open"), "simpleos-backup")),
                           (_("Create a restore point now"), _("The first one can take 10–20 minutes"),
                            spawn_button(_("Create"), "simpleos-backup", "--create", style="suggested-action"))]))
        self.show_all_now()

class SecurityPage(Page):
    title = _("Password & Security")

    def refresh(self):
        self.clear()
        if not live_session():
            self.put(card([(_("Password"), _("The password you sign in with"),
                            button(_("Change…"), lambda: own_password_dialog(self.win))),
                           (_("Users"), _("Add accounts, administrators, automatic sign-in"),
                            button(_("Open"), lambda: self.win.open("users")))]))
        fw = Gtk.Switch(active=c.firewall_on())
        fw.connect("notify::active", self.set_firewall)
        self.put(card([(_("Firewall"), _("Blocks connections from other devices to this computer – "
                        "browsing, printing and games keep working"), fw)]))
        self.put(card([(_("Screen lock"), _("Lock when the screen turns off: Power"),
                        button(_("Open"), lambda: self.win.open("power")))]))
        self.show_all_now()

    def set_firewall(self, sw, _p):
        want = sw.get_active()
        if want == c.firewall_on():
            return
        sw.set_sensitive(False)

        def done(res):
            # 126/127 = password dialog cancelled -> back silently; otherwise only the new state counts
            if getattr(res, "returncode", 1) not in (126, 127) and c.firewall_on() != want:
                self.win.error(_("The firewall could not be changed."))
            self.refresh()
        bg(lambda: cmd("pkexec", c.HELPER, "--firewall", "on" if want else "off", timeout=120), done)

def users_helper(*args, password=None):
    """pkexec simpleos-users-helper …; the password (if any) as one line on stdin. CompletedProcess."""
    try:
        return subprocess.run(["pkexec", c.USERS_HELPER, *args], input=(password + "\n") if password is not None
                              else None, capture_output=True, text=True, timeout=180)
    except (OSError, subprocess.TimeoutExpired) as err:
        return subprocess.CompletedProcess(args, 1, "", f"ERROR: {err}")

def helper_failed(res, what):
    """None if it worked or the password dialog was cancelled, else the message to show"""
    rc = getattr(res, "returncode", 1)
    if rc in (0, 126, 127):
        return None
    for line in (getattr(res, "stderr", "") or "").splitlines():
        if line.startswith("ERROR: "):
            text = line[7:].strip()
            return f"{what}: {text[0].upper() + text[1:]}." if text else what + "."
    return what + "."

def password_entry(placeholder):
    e = Gtk.Entry(visibility=False, placeholder_text=placeholder, activates_default=True)
    e.set_input_purpose(Gtk.InputPurpose.PASSWORD)
    return e

def own_password_dialog(parent):
    """Change your own password: passwd asks for the current one (also for the keyring: libpam-gnome-keyring
    changes the keyring's password along with it)"""
    d = Gtk.Dialog(title=_("Change your password"), transient_for=parent, modal=True)
    d.add_buttons(_("Cancel"), Gtk.ResponseType.CANCEL, _("Change"), Gtk.ResponseType.OK)
    d.set_default_response(Gtk.ResponseType.OK)
    box = d.get_content_area()
    box.set_spacing(8)
    box.set_border_width(14)
    old, new, again = password_entry(_("Current password")), password_entry(_("New password")), password_entry(_("Repeat the new password"))
    msg = label("", wrap=True)
    for w in (label(_("Use at least 8 characters. Your keyring (saved passwords) keeps working with the new one.")),
              old, new, again, msg):
        box.add(w)
    d.show_all()
    while True:
        if d.run() != Gtk.ResponseType.OK:
            break
        if not new.get_text():   # the current one may be empty – an account without a password (#234)
            msg.set_markup(_("<b>Please fill in all fields.</b>"))
            continue
        if new.get_text() != again.get_text():
            msg.set_markup(_("<b>The two new passwords don't match.</b>"))
            continue
        d.set_sensitive(False)
        msg.set_text(_("Changing the password …"))
        result = {}
        # read the entries here, in the GTK thread – not inside the background job (#175)
        old_pw, new_pw = old.get_text(), new.get_text()

        def work():
            return c.change_own_password(old_pw, new_pw)

        loop = GLib.MainLoop()

        def done(res):
            result["res"] = res
            loop.quit()
        bg(work, done)
        loop.run()            # wait for the background thread, the window keeps drawing
        d.set_sensitive(True)
        ok, text = result["res"] if isinstance(result.get("res"), tuple) else (False, _("The password could not be changed."))
        if ok:
            d.destroy()
            info = Gtk.MessageDialog(transient_for=parent, modal=True, message_type=Gtk.MessageType.INFO,
                                     buttons=Gtk.ButtonsType.OK, text=_("Your password was changed."))
            info.run()
            info.destroy()
            return True
        msg.set_markup(f"<b>{GLib.markup_escape_text(text)}</b>")
    d.destroy()
    return False

class UsersPage(Page):
    title = _("Users")

    def avatar(self, user, size):
        pic = c.user_picture(user)
        if pic:
            try:
                from gi.repository import GdkPixbuf
                return Gtk.Image.new_from_pixbuf(GdkPixbuf.Pixbuf.new_from_file_at_scale(pic, size, size, True))
            except Exception:  # noqa: BLE001 – a broken picture: the default one
                pass
        img = Gtk.Image.new_from_icon_name("avatar-default", Gtk.IconSize.DIALOG)
        img.set_pixel_size(size)
        return img

    def refresh(self):
        self.clear()
        self.users = c.users_list()
        self.me = os.environ.get("USER") or Path.home().name
        self.live = live_session()
        auto = c.autologin_user()
        if self.live:
            self.note(_("This is the live session – user accounts can be managed once Simple OS is installed."))
        lst = Gtk.ListBox(selection_mode=Gtk.SelectionMode.NONE)
        lst.get_style_context().add_class("frame")
        for u in self.users:
            row = Gtk.Box(spacing=12, margin=10)
            row.pack_start(self.avatar(u, 40), False, False, 0)
            texts = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2, valign=Gtk.Align.CENTER)
            texts.pack_start(label(_("{name}  (you)").format(name=u["full"]) if u["name"] == self.me else u["full"]), False, False, 0)
            sub = f'{u["name"]} · {_("Administrator") if u["admin"] else _("Standard user")}'
            if u["name"] == auto:
                sub += _(" · signs in automatically")
            texts.pack_start(label(sub, dim=True), False, False, 0)
            row.pack_start(texts, True, True, 0)
            if not self.live:
                b = button(_("Change…"), lambda user=u: self.edit(user))
                b.set_valign(Gtk.Align.CENTER)
                row.pack_end(b, False, False, 0)
            lst.add(row)
        self.put(lst)
        if not self.live:
            actions = Gtk.Box(spacing=8)
            actions.pack_start(button(_("Add a user…"), self.add_user, "suggested-action"), False, False, 0)
            if len(self.users) > 1:
                actions.pack_start(button(_("Switch user"), self.switch_user), False, False, 0)
            self.put(actions)
            combo = Gtk.ComboBoxText()
            combo.append("off", _("Off"))
            for u in self.users:
                combo.append(u["name"], u["full"])
            combo.set_active_id(auto if any(u["name"] == auto for u in self.users) else "off")
            combo.connect("changed", self.set_autologin)
            self.put(card([(_("Sign in automatically"), _("Start without the login screen. Anyone who turns on this "
                            "computer gets in, and the keyring (saved passwords) asks for its password once."),
                            combo)]))
        self.note(_("Administrators can install apps and change settings for everyone. Standard users use the "
                  "computer and change their own settings – for everything else they need an administrator's "
                  "password."))
        self.show_all_now()

    def run_helper(self, what, *args, password=None, then=None, always=None):
        """In the background; afterwards an error (if any) and a fresh page. then: only after success,
        always: whatever the result (also a cancelled password dialog)"""
        def done(res):
            text = helper_failed(res, what)
            if text:
                self.win.error(text)
            if then and not text and getattr(res, "returncode", 1) == 0:
                then()
            if always:
                always()
            self.refresh()
        bg(lambda: users_helper(*args, password=password), done)

    def set_autologin(self, combo):
        who = combo.get_active_id() or "off"
        if who == (c.autologin_user() or "off"):
            return
        self.run_helper(_("Automatic sign-in could not be changed"), "--autologin", who)

    def switch_user(self):
        env = dict(os.environ)
        env.setdefault("XDG_SEAT_PATH", "/org/freedesktop/DisplayManager/Seat0")
        try:
            subprocess.Popen(["dm-tool", "switch-to-greeter"], env=env, start_new_session=True,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except OSError:
            self.win.error(_("Could not switch to the login screen."))

    def add_user(self):
        d = Gtk.Dialog(title=_("Add a user"), transient_for=self.win, modal=True)
        d.add_buttons(_("Cancel"), Gtk.ResponseType.CANCEL, _("Add"), Gtk.ResponseType.OK)
        d.set_default_response(Gtk.ResponseType.OK)
        d.set_default_size(420, -1)
        box = d.get_content_area()
        box.set_spacing(8)
        box.set_border_width(14)
        full = Gtk.Entry(placeholder_text=_("Full name, e.g. Anna Müller"), activates_default=True)
        uname = Gtk.Entry(placeholder_text=_("User name"), activates_default=True)
        pw, pw2 = password_entry(_("Password")), password_entry(_("Repeat the password"))
        standard = Gtk.RadioButton.new_with_label(None, _("Standard user – uses the computer, changes own settings"))
        admin = Gtk.RadioButton.new_with_label_from_widget(standard, _("Administrator – can install apps and change "
                                                                     "settings for everyone"))
        msg = label("")
        taken = {u["name"] for u in self.users}
        edited = {"name": False}
        full.connect("changed", lambda e: edited["name"] or uname.set_text(c.suggest_username(e.get_text(), taken)))
        uname.connect("key-press-event", lambda *_: edited.__setitem__("name", True) or False)
        for w in (label(_("Name")), full, label(_("User name (for signing in, small letters)"), dim=True), uname,
                  label(_("Password")), pw, pw2, label(_("Account type")), standard, admin, msg):
            box.add(w)
        d.show_all()
        while d.run() == Gtk.ResponseType.OK:
            name, user = full.get_text().strip(), uname.get_text().strip()
            problem = (None if c.valid_fullname(name) else _("Please type a name (without : , =).")) or \
                      (None if c.valid_username(user) else _("The user name may only have small letters, digits, "
                                                         "- and _, and must start with a letter.")) or \
                      (None if user not in taken else _('The user name {user} is taken already.').format(user=user)) or \
                      (None if pw.get_text() else _("Please choose a password.")) or \
                      (None if pw.get_text() == pw2.get_text() else _("The two passwords don't match."))
            if problem:
                msg.set_markup(f"<b>{GLib.markup_escape_text(problem)}</b>")
                continue
            # read everything BEFORE destroy(): a destroyed Gtk.Entry returns "" (#150)
            password, kind = pw.get_text(), "admin" if admin.get_active() else "standard"
            d.destroy()
            self.run_helper(_("The account could not be created"), "--create", user, name, kind, password=password)
            return
        d.destroy()

    def edit(self, u):
        me = u["name"] == self.me
        last_admin = u["admin"] and sum(x["admin"] for x in self.users) <= 1
        d = Gtk.Dialog(title=u["full"], transient_for=self.win, modal=True)
        d.add_buttons(_("Close"), Gtk.ResponseType.CLOSE)
        d.set_default_size(440, -1)
        box = d.get_content_area()
        box.set_spacing(10)
        box.set_border_width(14)

        after = {}

        def close_then(fn):
            """the action runs once the dialog is closed (it may open its own dialog) – so it must not read the
            widgets: a destroyed Gtk.Entry returns "" (#150, #242). Read them in the handler and pass them in."""
            return lambda *_: (after.setdefault("fn", fn), d.response(Gtk.ResponseType.CLOSE))

        head = Gtk.Box(spacing=12)
        head.pack_start(self.avatar(u, 64), False, False, 0)
        pics = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6, valign=Gtk.Align.CENTER)
        pics.pack_start(button(_("Choose a picture…"), close_then(lambda: self.choose_picture(u))), False, False, 0)
        if c.user_picture(u):
            pics.pack_start(button(_("Remove the picture"), close_then(lambda: self.set_picture(u, None))), False, False, 0)
        head.pack_start(pics, False, False, 0)
        box.add(head)

        name = Gtk.Entry(text=u["full"], activates_default=False)
        save = button(_("Save"), lambda *_: close_then(
            lambda full=name.get_text().strip(): self.set_name(u, full))())
        row = Gtk.Box(spacing=8)
        row.pack_start(name, True, True, 0)
        row.pack_start(save, False, False, 0)
        box.add(label(_("Full name")))
        box.add(row)

        kind = Gtk.ComboBoxText()
        kind.append("admin", _("Administrator"))
        kind.append("standard", _("Standard user"))
        kind.set_active_id("admin" if u["admin"] else "standard")
        kind.set_sensitive(not me and not last_admin)
        kind.connect("changed", lambda c: close_then(
            lambda on="on" if c.get_active_id() == "admin" else "off": self.run_helper(
                _("The account type could not be changed"), "--admin", u["name"], on))())
        box.add(label(_("Account type")))
        box.add(kind)
        if me or last_admin:
            box.add(label(_("You can't make your own account a standard user here.") if me else
                          _("This is the only administrator – make another account an administrator first."), dim=True))

        pwb = button(_("Change password…"), close_then(lambda: own_password_dialog(self.win) if me
                                                     else self.set_password(u)))
        pwb.set_halign(Gtk.Align.START)
        box.add(pwb)
        if not me:
            delete = button(_("Delete this account…"), close_then(lambda: self.delete(u)), "destructive-action")
            delete.set_halign(Gtk.Align.START)
            delete.set_sensitive(not last_admin)
            box.add(delete)
        d.show_all()
        d.run()
        d.destroy()
        if "fn" in after:
            after["fn"]()

    def set_name(self, u, full):
        if full == u["full"] or not full:
            return
        if not c.valid_fullname(full):
            return self.win.error(_("Please type a name without : , ="))
        if u["name"] == self.me and c.accounts_set_own("SetRealName", full):
            return self.refresh()
        self.run_helper(_("The name could not be changed"), "--name", u["name"], full)

    def choose_picture(self, u):
        fc = Gtk.FileChooserDialog(title=_("Choose a picture"), transient_for=self.win,
                                   action=Gtk.FileChooserAction.OPEN)
        fc.add_buttons(_("Cancel"), Gtk.ResponseType.CANCEL, _("Choose"), Gtk.ResponseType.OK)
        filt = Gtk.FileFilter()
        filt.set_name(_("Pictures"))
        for pattern in ("*.png", "*.jpg", "*.jpeg", "*.PNG", "*.JPG", "*.JPEG", "*.webp", "*.gif"):
            filt.add_pattern(pattern)
        fc.add_filter(filt)
        pictures = Path(GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_PICTURES) or Path.home() / "Pictures")
        if pictures.is_dir():
            fc.set_current_folder(str(pictures))
        ok = fc.run() == Gtk.ResponseType.OK
        src = fc.get_filename()
        fc.destroy()
        if ok and src:
            self.set_picture(u, src)

    def set_picture(self, u, src):
        import tempfile
        if src is None:
            if u["name"] == self.me and c.accounts_set_own("SetIconFile", ""):
                return self.refresh()
            return self.run_helper(_("The picture could not be removed"), "--picture", u["name"], "none")
        fd, tmp = tempfile.mkstemp(prefix="simpleos-picture-", suffix=".png")
        os.close(fd)
        if not c.square_picture(src, tmp):
            os.unlink(tmp)
            return self.win.error(_("This picture can't be used. Please choose a PNG or JPEG picture."))
        if u["name"] == self.me and c.accounts_set_own("SetIconFile", tmp):
            os.unlink(tmp)
            return self.refresh()
        # the scaled copy goes also when the password dialog is cancelled or the helper fails (#175)
        self.run_helper(_("The picture could not be changed"), "--picture", u["name"], tmp,
                        always=lambda: os.path.exists(tmp) and os.unlink(tmp))

    def set_password(self, u):
        d = Gtk.Dialog(title=_('New password for {name}').format(name=u['full']), transient_for=self.win, modal=True)
        d.add_buttons(_("Cancel"), Gtk.ResponseType.CANCEL, _("Set password"), Gtk.ResponseType.OK)
        d.set_default_response(Gtk.ResponseType.OK)
        box = d.get_content_area()
        box.set_spacing(8)
        box.set_border_width(14)
        pw, pw2 = password_entry(_("New password")), password_entry(_("Repeat the new password"))
        msg = label("")
        for w in (label(_('{name} signs in with this password from now on. Their keyring (passwords saved in the browser '
                          'and apps) keeps the old password: they will be asked for it once, or can start a new keyring.').format(name=u['full']), wrap=True), pw, pw2, msg):
            box.add(w)
        d.show_all()
        while d.run() == Gtk.ResponseType.OK:
            if not pw.get_text() or pw.get_text() != pw2.get_text():
                msg.set_markup("<b>" + (_("Please type the password twice.") if not pw.get_text() else
                                        _("The two passwords don't match.")) + "</b>")
                continue
            password = pw.get_text()   # before destroy(): a destroyed Gtk.Entry returns "" (#150)
            d.destroy()
            self.run_helper(_("The password could not be changed"), "--password", u["name"], password=password)
            return
        d.destroy()

    def delete(self, u):
        d = Gtk.Dialog(title=_('Delete {name}?').format(name=u['full']), transient_for=self.win, modal=True)
        d.add_buttons(_("Cancel"), Gtk.ResponseType.CANCEL, _("Delete"), Gtk.ResponseType.OK)
        d.get_widget_for_response(Gtk.ResponseType.OK).get_style_context().add_class("destructive-action")
        box = d.get_content_area()
        box.set_spacing(8)
        box.set_border_width(14)
        keep = Gtk.RadioButton.new_with_label(None, _('Keep their files (in {folder} – only an administrator can open them)').format(folder=u['home']))
        remove = Gtk.RadioButton.new_with_label_from_widget(keep, _("Delete their files too – this can't be undone"))
        for w in (label(_('{name} can no longer sign in to this computer.').format(name=u['full'])), keep, remove):
            box.add(w)
        d.show_all()
        ok = d.run() == Gtk.ResponseType.OK
        gone = remove.get_active()
        d.destroy()
        if ok:
            self.run_helper(_("The account could not be deleted"), "--delete", u["name"], "remove" if gone else "keep")

class SystemPage(Page):
    title = _("System & Updates")

    def refresh(self):
        self.clear()
        ver = os_version()
        self.put(card([(f"Simple OS {ver}".strip(), _("Based on Debian 12 “bookworm”"),
                        spawn_button(_("What's new"), "simpleos-whats-new")),
                       (_("Software Updates"), _("Simple OS, apps and security fixes"),
                        spawn_button(_("Open"), "simpleos-update", style="suggested-action"))]))
        self.put(label(_("<b>Hardware &amp; Drivers</b>"), markup=True))
        hw = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        hw.pack_start(card([(_("Checking graphics, Wi-Fi and CPU…"), None, Gtk.Spinner(active=True))]),
                      False, False, 0)
        self.put(hw)
        bg(c.drivers_report, lambda rep: self.show_drivers(hw, rep))
        self.put(label("<b>" + _("Help") + "</b>", markup=True))
        self.put(card([(_("Task Manager"), _("See what slows the computer down · Ctrl+Shift+Esc"),
                        spawn_button(_("Open"), "simpleos-taskmanager")),
                       (_("Setup Wizard"), _("Run the first-start setup again (Wi-Fi, browser, apps)"),
                        spawn_button(_("Open"), "simpleos-welcome-wizard")),
                       (_("Report a problem"), _("Saves details about this computer for a bug report"),
                        spawn_button(_("Report"), "simpleos-report"))]))
        self.show_all_now()

    def show_drivers(self, hw, rep):
        for c in hw.get_children():
            hw.remove(c)
        if not isinstance(rep, dict):
            hw.pack_start(card([(_("Hardware could not be checked"), str(rep) or None, None)]), False, False, 0)
            hw.show_all()
            return
        rows = []
        for g in rep.get("gpu") or [{"name": _("No graphics card found"), "status": ""}]:
            rows.append((_('Graphics · {name}').format(name=g['name']), g["status"] or None, None))
        for w in rep.get("wifi") or [{"name": _("No Wi-Fi adapter found"), "status": ""}]:
            rows.append((_('Wi-Fi · {name}').format(name=w['name']), w["status"] or None, None))
        cpu = rep.get("cpu") or {}
        rows.append((_('CPU · {name}').format(name=cpu.get('name', 'Unknown')), cpu.get("status"), None))
        todo = rep.get("recommended") or []
        if todo:
            b = spawn_button(_("Install Recommended Drivers"), "simpleos-drivers", "--install", style="suggested-action")
            rows.append((_("1 package recommended") if len(todo) == 1 else
                         _("{count} packages recommended").format(count=len(todo)),
                         ", ".join(todo), b))
        else:
            rows.append((_("All recommended drivers are installed"), None, None))
        hw.pack_start(card(rows), False, False, 0)
        for n in rep.get("notes") or []:
            hw.pack_start(label(n, dim=True), False, False, 0)
        hw.show_all()

def text_scale():
    """How much bigger the text is than GTK's pixel sizes: 1.5 at the display scale 150 % (#41: Xft/DPI 144, window
    scale 1 – only the text grows); at 200 % GTK scales everything itself (window scale 2, gtk-xft-dpi stays 96)"""
    try:
        dpi = Gtk.Settings.get_default().props.gtk_xft_dpi / 1024
    except Exception:  # no settings (tests): as before
        return 1.0
    return max(1.0, dpi / 96) if dpi > 0 else 1.0

class Window(Gtk.ApplicationWindow):
    def __init__(self, app):
        super().__init__(application=app, title=_("Control Center"))
        ts = text_scale()
        w, h = int(900 * ts), int(680 * ts)
        try:   # never bigger than the screen (125 % on a 1366x768 laptop)
            import gi
            gi.require_version("Gdk", "3.0")
            from gi.repository import Gdk
            wa = Gdk.Display.get_default().get_primary_monitor().get_workarea()
            w, h = min(w, int(wa.width * 0.95)), min(h, int(wa.height * 0.9))
        except Exception:
            pass
        self.set_default_size(w, h)
        self.set_icon_name("preferences-system")
        self.set_position(Gtk.WindowPosition.CENTER)
        hb = Gtk.HeaderBar(show_close_button=True, title=_("Control Center"))
        self.set_titlebar(hb)
        pane = Gtk.Box()
        self.side = Gtk.ListBox()
        self.side.get_style_context().add_class("sidebar")
        # a line between the groups of pages
        self.side.set_header_func(lambda row, before: row.set_header(
            Gtk.Separator() if before and row.key in c.GROUP_STARTS else None))
        side_scroll = Gtk.ScrolledWindow(hscrollbar_policy=Gtk.PolicyType.NEVER)
        side_scroll.set_size_request(int(220 * ts), -1)
        side_scroll.add(self.side)
        self.stack = Gtk.Stack(transition_type=Gtk.StackTransitionType.CROSSFADE)
        self.pages = {}
        classes = {"system": SystemPage, "notifications": NotificationsPage, "keyboard": KeyboardPage,
                   "printers": PrintersPage, "apps": AppsPage, "datetime": DateTimePage, "storage": StoragePage,
                   "security": SecurityPage, "language": LanguagePage, "users": UsersPage,
                   "sound": SoundPage, "display": DisplayPage, "wifi": WifiPage, "bluetooth": BluetoothPage,
                   "appearance": AppearancePage, "input": InputPage, "power": PowerPage}
        for key, title, icon in c.PAGES:
            row = Gtk.ListBoxRow()
            row.key = key
            b = Gtk.Box(spacing=10, margin=7)
            b.pack_start(Gtk.Image.new_from_icon_name(icon, Gtk.IconSize.LARGE_TOOLBAR), False, False, 0)
            b.pack_start(label(title), False, False, 0)
            row.add(b)
            self.side.add(row)
            page = classes[key](self)
            self.pages[key] = page
            self.stack.add_named(page, key)
        self.side.connect("row-selected", lambda _l, row: row and self.open(row.key, select=False))
        pane.pack_start(side_scroll, False, False, 0)
        pane.pack_start(Gtk.Separator(orientation=Gtk.Orientation.VERTICAL), False, False, 0)
        pane.pack_start(self.stack, True, True, 0)
        self.add(pane)
        self.show_all()

    def open(self, key, select=True):
        key = c.ALIASES.get(key, key)
        key = key if key in self.pages else c.PAGES[0][0]
        if select:
            for row in self.side.get_children():
                if row.key == key:
                    # an already selected row emits no "row-selected": show the page and refresh it directly
                    if self.side.get_selected_row() is row:
                        break
                    self.side.select_row(row)   # triggers open(select=False)
                    return
        self.stack.set_visible_child_name(key)
        self.pages[key].refresh()

    def error(self, text):
        d = Gtk.MessageDialog(transient_for=self, modal=True, message_type=Gtk.MessageType.WARNING,
                              buttons=Gtk.ButtonsType.OK, text=text)
        d.run()
        d.destroy()

    def ask_password(self, ssid):
        d = Gtk.Dialog(title=_('Connect to {ssid}').format(ssid=ssid), transient_for=self, modal=True)
        d.add_buttons(_("Cancel"), Gtk.ResponseType.CANCEL, _("Connect"), Gtk.ResponseType.OK)
        d.set_default_response(Gtk.ResponseType.OK)
        entry = Gtk.Entry(visibility=False, activates_default=True, placeholder_text=_("Wi-Fi password"))
        box = d.get_content_area()
        box.set_spacing(8)
        box.set_border_width(12)
        box.add(label(_('Enter the password for “{ssid}”.').format(ssid=ssid)))
        box.add(entry)
        d.show_all()
        ok = d.run() == Gtk.ResponseType.OK
        text = entry.get_text()
        d.destroy()
        return text if ok else None


class App(Gtk.Application):
    def __init__(self):
        flags = Gio.ApplicationFlags.HANDLES_COMMAND_LINE
        if selftest:
            flags |= Gio.ApplicationFlags.NON_UNIQUE
        super().__init__(application_id="org.simpleos.ControlCenter", flags=flags)
        self.win = None

    def do_command_line(self, line):
        args = line.get_arguments()[1:]
        if not self.win:
            self.win = Window(self)
        # the window first, then the page (#201): opened from the taskbar (Sound, Display, Power …) the page's
        # tool calls ran before anything appeared – on a Core 2 Duo a few hundred ms of nothing
        self.win.present()
        GLib.idle_add(lambda page=args[0] if args else c.PAGES[0][0]: self.win.open(page) and False)
        if selftest:
            keys = [k for k, _t, _i in c.PAGES]

            def step():
                if keys:
                    self.win.open(keys.pop(0))
                    return True
                GLib.timeout_add(1500, finish)   # wait for the background calls of the last page
                return False

            def finish():
                dump = os.environ.get("SIMPLEOS_CC_SELFTEST_DUMP")
                try:
                    if dump:
                        dump_pages(self.win, dump)
                    if os.environ.get("SIMPLEOS_CC_SELFTEST_ACT") == "1":
                        act_pages(self.win)
                        GLib.timeout_add(2500, self.quit)   # the switches' background calls
                        return False
                except Exception as err:   # counted like every other self-test error
                    errors.append(err)
                self.quit()
                return False
            GLib.timeout_add(700, step)
        return 0


def run(program, argv):
    """The Control Center window; program = the simpleos-control-center module (its logic)"""
    global c
    c = program
    if selftest:
        def hook(etype, value, tb):
            errors.append(value)
            sys.__excepthook__(etype, value, tb)
        sys.excepthook = hook
    rc = App().run(argv)
    if errors:
        print(f"simpleos-control-center: {len(errors)} error(s) in self-test", file=sys.stderr)
        return 1
    return rc
