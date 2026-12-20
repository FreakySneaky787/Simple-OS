"""Control Center pages: Sound, Display, Appearance, Notifications (#200)"""
import os
import shutil
from pathlib import Path

import gi

gi.require_version("Gtk", "3.0")
from gi.repository import GLib, Gtk  # noqa: E402

from simpleos.i18n import _  # noqa: E402
from simpleos.gtkui import ask, bg, button, card, debounce, label  # noqa: E402
from simpleos.run import run as cmd  # noqa: E402
from simpleos.cc.base import Page, spawn_button  # noqa: E402

c = None   # the simpleos-control-center program: its logic and lists (simpleos.cc.window.run() sets it)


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
        def unmuted():                         # set_volume unmuted the output -> update the switch
            if mute.get_active():
                mute.set_active(False)
        debounce(vol, 150, lambda s: (c.set_volume(s.get_value(), "sink"), unmuted()))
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
        debounce(mic, 150, lambda s: c.set_volume(s.get_value(), "source"))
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
            debounce(bright, 150, lambda s: cmd("simpleos-osd", "brightness", "set", str(int(s.get_value()))))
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
        debounce(warm, 400, lambda s: cmd("simpleos-nightlight", "--temp", str(int(s.get_value())), timeout=20))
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
            if ask(self.win, _("The scale has changed"), _("Apps that are open, like Firefox or the Terminal, use the new "
                   "size after you close and open them again. Signing out applies it everywhere."), "OK", _("Sign out"),
                   Gtk.MessageType.INFO):
                c.spawn("openbox", "--exit")
        bg(lambda: cmd("simpleos-scale", "--set", value, timeout=60), done)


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
