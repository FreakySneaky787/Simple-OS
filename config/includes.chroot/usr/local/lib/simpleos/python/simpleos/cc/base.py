"""Control Center: what every page is built from – the page itself (title, rows, loading in the background)
and a button that starts a program (#200)."""

import gi

gi.require_version("Gtk", "3.0")
from gi.repository import GLib, Gtk  # noqa: E402

from simpleos.gtkui import bg, button, label  # noqa: E402

c = None   # the simpleos-control-center program: its logic and lists (simpleos.cc.window.run() sets it)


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
