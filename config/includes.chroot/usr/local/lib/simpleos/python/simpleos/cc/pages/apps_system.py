"""Control Center pages: Apps, Date & Time, Language & Region, Storage, Password & Security, Users,
System (#200)"""
import os
import subprocess
from pathlib import Path

import gi

gi.require_version("Gtk", "3.0")
from gi.repository import GLib, Gtk  # noqa: E402

from simpleos.i18n import _  # noqa: E402
from simpleos.live import is_live as live_session  # noqa: E402
from simpleos.log import log_path  # noqa: E402
from simpleos.os_release import debian, version as os_version  # noqa: E402
from simpleos import progress  # noqa: E402
from simpleos.gtkui import ask, bg, button, card, label  # noqa: E402
from simpleos.run import run as cmd  # noqa: E402
from simpleos.cc.base import Page, spawn_button  # noqa: E402

c = None   # the simpleos-control-center program: its logic and lists (simpleos.cc.window.run() sets it)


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
            if ask(self.win, _("Sign out now to use the new formats?") if what == "formats" else
                   _("Sign out now to use the new language?"), _("Save your work first – open apps will close."),
                   _("Later"), _("Sign out")):
                c.spawn("openbox", "--exit")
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
        number, name = debian()
        self.put(card([(f"Simple OS {ver}".strip(), _("Based on Debian {number} “{name}”").format(number=number, name=name),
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
