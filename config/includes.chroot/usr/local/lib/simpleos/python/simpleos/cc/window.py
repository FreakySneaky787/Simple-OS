"""Control Center – the window and the application (GTK); the pages are in simpleos.cc.pages (#200).

Moved out of main() of bin/simpleos-control-center (#200), where all of it was defined as closures two indent levels
deep – nothing could be imported, tested or moved. The logic – tool calls, settings files, lists, no GTK – stays in
the program; this module reaches it as `c` (set by run()), so the verify hook can still load the program without GTK
and replace its functions one by one. Imported only by the program's main() (GTK and a display from here on)."""
import os
import sys

import gi

gi.require_version("Gtk", "3.0")
from gi.repository import Gio, GLib, Gtk  # noqa: E402

from simpleos.i18n import _  # noqa: E402
from simpleos.gtkui import label  # noqa: E402
from simpleos import gtkui  # noqa: E402
from simpleos.cc import base  # noqa: E402
from simpleos.cc.pages import apps_system, connections, devices, screen_sound  # noqa: E402
from simpleos.cc.pages.apps_system import (AppsPage, DateTimePage, LanguagePage, SecurityPage,  # noqa: E402
                                           StoragePage, SystemPage, UsersPage)
from simpleos.cc.pages.connections import BluetoothPage, WifiPage  # noqa: E402
from simpleos.cc.pages.devices import InputPage, KeyboardPage, PowerPage, PrintersPage  # noqa: E402
from simpleos.cc.pages.screen_sound import AppearancePage, DisplayPage, NotificationsPage, SoundPage  # noqa: E402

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
        gtkui.error(self, text)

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
    for module in (base, apps_system, connections, devices, screen_sound):   # each reaches the logic as `c`
        module.c = program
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
