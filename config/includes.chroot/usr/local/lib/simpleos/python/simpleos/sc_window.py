"""Software Center – the window (GTK, #217): moved out of main() of bin/simpleos-software-center, where it was
defined inside the function – nothing could be imported or tested. The logic (catalog, commands, status, no GTK)
stays in the program; run() hands its names to this module, so the methods use them as before. Imported only by the
program's main() – its --list needs no GTK."""
import os
import shutil
import subprocess
import sys

import gi

gi.require_version("Gtk", "3.0")
from gi.repository import Gio, GLib, Gtk  # noqa: E402

from simpleos import gtkui  # noqa: E402
from simpleos.gtkui import bg, label  # noqa: E402
from simpleos.i18n import _  # noqa: E402
from simpleos.notify import notify as send  # noqa: E402
from simpleos.run import c_env  # noqa: E402
from simpleos.components import flatpak_installed  # noqa: E402
from simpleos.progress import follow, time_left  # noqa: E402
from simpleos.progress_protocol import State  # noqa: E402

# The program's catalog and commands this window uses – run() sets them from bin/simpleos-software-center
PROGRAM_NAMES = ("CATALOG", "CATEGORIES", "LOW_SPACE_MB", "OFFICE_MENU", "WINDOWS_APP", "explain", "free_mb",
                 "install_cmd", "matches", "open_cmd", "remove_cmd", "status")
CATALOG = CATEGORIES = LOW_SPACE_MB = OFFICE_MENU = WINDOWS_APP = None
explain = free_mb = install_cmd = matches = open_cmd = remove_cmd = status = None

selftest = os.environ.get("SIMPLEOS_SC_SELFTEST") in ("1", "close")
errors = []   # the self-test's exceptions

class Store(Gtk.ApplicationWindow):
    def __init__(self, app):
        super().__init__(application=app, title=_("Software Center"))
        self.set_default_size(820, 640)
        self.set_icon_name("system-software-install")
        self.set_position(Gtk.WindowPosition.CENTER)
        self.connect("delete-event", self.on_close)
        self.busy = None        # key of the running installation
        self.busy_text = ""     # "Installing Gaming Support"
        self.category = "All"
        self.states = {}
        self.flatpaks = {}      # App-ID -> "system" | "user"
        hb = Gtk.HeaderBar(show_close_button=True, title=_("Software Center"))
        self.search = Gtk.SearchEntry(placeholder_text=_("Search apps"))
        self.search.connect("search-changed", lambda *_: self.fill())
        hb.pack_start(self.search)
        more = Gtk.MenuButton(label=_("More apps"))
        menu = Gtk.Menu()
        for text, cmdline in ((_("Browse Flathub (Bazaar)"), ["simpleos-software"]),
                              (_("GNOME Software (all apps and system packages)"), ["gnome-software"])):
            item = Gtk.MenuItem(label=text)
            item.connect("activate", lambda _i, c=cmdline: self.spawn(c))
            menu.append(item)
        menu.show_all()
        more.set_popup(menu)
        hb.pack_end(more)
        self.set_titlebar(hb)
        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        cats = Gtk.Box(spacing=6, margin=10)
        group = None
        for c in CATEGORIES:
            rb = Gtk.RadioButton.new_with_label_from_widget(group, _(c))
            rb.set_mode(False)          # look like buttons
            group = group or rb
            rb.connect("toggled", lambda b, c=c: b.get_active() and self.set_category(c))
            cats.pack_start(rb, False, False, 0)
        outer.pack_start(cats, False, False, 0)
        self.progress = Gtk.ProgressBar(show_text=True, no_show_all=True, margin_start=10, margin_end=10)
        outer.pack_start(self.progress, False, False, 0)
        # The margin belongs to the scrolled window: as the list's own margin it showed the viewport's background
        # around the list – a black frame (very visible in light mode)
        scroll = Gtk.ScrolledWindow(hscrollbar_policy=Gtk.PolicyType.NEVER, margin_start=10, margin_end=10,
                                    margin_bottom=10)
        self.list = Gtk.ListBox(selection_mode=Gtk.SelectionMode.NONE)
        self.list.get_style_context().add_class("frame")
        scroll.add(self.list)
        outer.pack_start(scroll, True, True, 0)
        if not shutil.which("flatpak"):
            outer.pack_end(label(_("Flatpak is missing – only system apps can be installed."), dim=True), False, False, 6)
        self.add(outer)
        self.show_all()
        self.reload()

    def on_close(self, *_args):
        if self.busy is None:
            return False        # close; the program ends with its last window
        # hide instead: this process reads the installation's output (see the top), done() ends the program
        self.hide()
        self.notify(_("{doing} continues in the background. You'll get a message when it's "
                      "done.").format(doing=self.busy_text))
        return True

    def spawn(self, cmdline):
        try:
            subprocess.Popen(cmdline, start_new_session=True)
        except OSError:
            self.error(_('{program} is not installed.').format(program=cmdline[0]))

    def set_category(self, c):
        self.category = c
        self.fill()

    def reload(self):
        def work():
            fl = flatpak_installed()
            return fl, {app[0]: status(app, fl) for app in CATALOG}

        def done(res):
            self.flatpaks, self.states = res
            self.fill()
        bg(work, done)

    def fill(self):
        for child in self.list.get_children():
            self.list.remove(child)
        shown = [a for a in CATALOG if matches(a, self.search.get_text(), self.category)]
        if not shown:
            self.list.add(label(_("No apps found. Try “More apps” for the full catalog."), dim=True))
        for app in shown:
            key, name, desc, cat, icon, source, _ident = app
            row = Gtk.Box(spacing=12, margin=10)
            img = Gtk.Image.new_from_icon_name(icon, Gtk.IconSize.DIALOG)
            img.set_pixel_size(48)
            row.pack_start(img, False, False, 0)
            texts = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
            texts.pack_start(label(f"<b>{GLib.markup_escape_text(name)}</b>", markup=True), False, False, 0)
            texts.pack_start(label(desc, dim=True), False, False, 0)
            texts.pack_start(label(f"{_(cat)} · {'Flathub' if source == 'flatpak' else 'Debian'}", dim=True),
                             False, False, 0)
            row.pack_start(texts, True, True, 0)
            st = self.states.get(key)
            btns = Gtk.Box(spacing=6)
            if st is None:
                btns.pack_start(Gtk.Spinner(active=True), False, False, 0)
            elif self.busy == key:
                btns.pack_start(label(_("Working…"), dim=True), False, False, 0)
            elif st == "installed":
                b = Gtk.Button(label=_("Open"))
                b.connect("clicked", lambda _b, a=app: self.spawn(open_cmd(a)))
                btns.pack_start(b, False, False, 0)
                if remove_cmd(app):
                    r = Gtk.Button(label=_("Remove"))
                    r.get_style_context().add_class("destructive-action")
                    r.set_sensitive(self.busy is None)
                    r.connect("clicked", lambda _b, a=app: self.confirm_remove(a))
                    btns.pack_start(r, False, False, 0)
            else:
                b = Gtk.Button(label=_("Install"))
                b.get_style_context().add_class("suggested-action")
                b.set_sensitive(self.busy is None)
                b.connect("clicked", lambda _b, a=app: self.install(a))
                btns.pack_start(b, False, False, 0)
            btns.set_valign(Gtk.Align.CENTER)
            row.pack_end(btns, False, False, 0)
            self.list.add(row)
        self.list.show_all()

    def confirm_remove(self, app):
        d = Gtk.MessageDialog(transient_for=self, modal=True, message_type=Gtk.MessageType.QUESTION,
                              buttons=Gtk.ButtonsType.OK_CANCEL, text=_('Remove {app}?').format(app=app[1]))
        if app[0] == "bottles":     # #165: say what happens to the Windows programs
            d.format_secondary_text(_("Your Windows programs and their files stay. Their menu entries are "
                                      "hidden until you install SOS Bridge again – then they come back."))
        else:
            d.format_secondary_text(_("Your files stay. The app's settings are kept for a later reinstall."))
        ok = d.run() == Gtk.ResponseType.OK
        d.destroy()
        if ok:
            self.do(app, remove_cmd(app, self.flatpaks.get(app[6], "system")), "Removing")

    def install(self, app, ask=True):
        # Gaming Support pre-seeds the Steam license (simpleos-system-setup --gaming): say so, as the Setup Wizard
        # does on its Extras page (#250)
        if app[0] == "steam" and ask:
            d = Gtk.MessageDialog(transient_for=self, modal=True, message_type=Gtk.MessageType.QUESTION,
                                  buttons=Gtk.ButtonsType.OK_CANCEL, text=_("Install Gaming Support?"))
            d.format_secondary_text(_("By installing it you accept the Steam license agreement "
                                      "(store.steampowered.com/subscriber_agreement)."))
            ok = d.run() == Gtk.ResponseType.OK
            d.destroy()
            if not ok:
                return
        # little space (especially live mode: RAM overlay) -> ask honestly beforehand instead of failing after minutes
        free = free_mb() if app[5] == "flatpak" else None
        if free is not None and free < LOW_SPACE_MB:
            d = Gtk.MessageDialog(transient_for=self, modal=True, message_type=Gtk.MessageType.WARNING,
                                  buttons=Gtk.ButtonsType.OK_CANCEL, text=_('Only {free} MB free – install {app} anyway?').format(
                                      free=free, app=app[1]))
            d.format_secondary_text(_("Large apps need 1–3 GB including their runtime. In Live mode, apps are kept "
                                    "in memory and are gone after a restart – install Simple OS first."))
            ok = d.run() == Gtk.ResponseType.OK
            d.destroy()
            if not ok:
                return
        self.do(app, install_cmd(app), "Installing")

    def do(self, app, cmdline, verb):
        # verb: "Installing" or "Removing" (a key – the texts are whole sentences for the translation)
        doing = (_("Installing {app}") if verb == "Installing" else _("Removing {app}")).format(app=app[1])
        self.busy, self.busy_text = app[0], doing
        self.fill()
        self.progress.set_text(_("{doing}… (this can take a few minutes)").format(doing=doing))
        self.progress.show()
        # pulse until real percentages arrive (PROGRESS lines), then a fixed bar + time left; the lines are read
        # like the progress window reads them (#202)
        state = State(doing)
        pulse = GLib.timeout_add(150, lambda: (state.pct is None and self.progress.pulse(), True)[1])

        def show(line):
            if not line.startswith(("STEP: ", "PROGRESS: ")):
                return False
            kind = state.feed(line)
            if kind == "step":
                self.progress.set_text(state.title)
            elif kind == "progress" and state.pct is not None:
                pct = int(state.pct)
                self.progress.set_fraction(pct / 100)
                self.progress.set_text(f"{state.title} · {pct}%{time_left(pct, state.t0, state.remaining)}")
            return False

        def work():
            try:
                # Flatpak in English: explain() reads its English lines (flathub-install sets it for installing).
                # Not for pkexec simpleos-system-setup – its own texts are translated
                env = c_env() if cmdline[0] == "flatpak" else None
                out = []

                def line_in(line):
                    line = line.strip()
                    out.append(line + "\n")
                    GLib.idle_add(show, line)
                # through a file, not a pipe (#250): the install finishes even if this window ends
                rc = follow(cmdline, line_in, env=env)
            except OSError as err:
                return 127, str(err)
            return rc, "".join(out)

        def done(res):
            GLib.source_remove(pulse)
            rc, out = res
            self.busy = None
            self.progress.hide()
            hidden = not self.get_visible()     # closed during the installation
            if rc != 0:
                print(f"simpleos-software-center: {' '.join(cmdline)} -> {rc}\n{out}", file=sys.stderr)
                if hidden:
                    self.present()  # the error needs the window; closing it then ends the program
                self.error(f"{app[1]}: {explain(rc, out)}")
            else:
                self.notify((_("{app} is installed.") if verb == "Installing" else
                             _("{app} is removed.")).format(app=app[1]))
                # LibreOffice/ONLYOFFICE: entries in the Openbox menu (Apps) follow what is installed
                if os.access(OFFICE_MENU, os.X_OK):
                    subprocess.Popen([OFFICE_MENU, "--reconfigure"], start_new_session=True)
                # SOS Bridge: its launcher as "SOS Bridge", the Windows programs' entries (#156, #165)
                if app[0] == "bottles" and os.access(WINDOWS_APP, os.X_OK):
                    subprocess.Popen([WINDOWS_APP, "--sync-menu"], start_new_session=True)
                if hidden:
                    return self.destroy()
            self.reload()
        bg(work, done)

    def notify(self, text):
        send(_("Software Center"), text, _("Software Center"), "system-software-install", wait=False)

    def error(self, text):
        gtkui.error(self, text)

class App(Gtk.Application):
    def __init__(self):
        # HANDLES_COMMAND_LINE: "--search X" of a second start reaches the window that is already open – the
        # Windows-installer window's "Open in the Software Center" only raised it, without the search (#175)
        flags = Gio.ApplicationFlags.HANDLES_COMMAND_LINE
        super().__init__(application_id="org.simpleos.SoftwareCenter",
                         flags=flags | Gio.ApplicationFlags.NON_UNIQUE if selftest else flags)
        self.win = None

    def do_command_line(self, command_line):
        args = command_line.get_arguments()
        search = args[args.index("--search") + 1] if "--search" in args[1:-1] else ""
        self.activate()
        if search and self.win:
            self.win.search.set_text(search)
        return 0

    def do_activate(self):
        if self.win:
            return self.win.present()   # started again: the same window (also when hidden during an installation)
        self.win = win = Store(self)
        if os.environ.get("SIMPLEOS_SC_SELFTEST") == "close":
            steam = next(a for a in CATALOG if a[0] == "steam")
            GLib.timeout_add(500, lambda: (win.install(steam, ask=False), False)[1])
            GLib.timeout_add(1000, lambda: (win.close(), False)[1])
        elif selftest:
            steps = [lambda: win.search.set_text("disc"), lambda: win.search.set_text(""),
                     *[(lambda c=c: win.set_category(c)) for c in CATEGORIES]]

            def step():
                if steps:
                    steps.pop(0)()
                    return True
                GLib.timeout_add(1500, win.destroy)
                return False
            GLib.timeout_add(500, step)


def run(program, argv):
    """The window; program = the simpleos-software-center module (its catalog and commands)"""
    globals().update({name: getattr(program, name) for name in PROGRAM_NAMES})
    if selftest:
        def hook(etype, value, tb):
            errors.append(value)
            sys.__excepthook__(etype, value, tb)
        sys.excepthook = hook
    rc = App().run(argv)
    if errors:
        print(f"simpleos-software-center: {len(errors)} error(s) in self-test", file=sys.stderr)
        return 1
    return rc
