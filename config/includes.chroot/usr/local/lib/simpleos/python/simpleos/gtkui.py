"""Small GTK 3 building blocks shared by Simple OS's windows (#200): the Control Center's pages, the Software Center.

Only what several windows repeat: work in the background with the result back in GTK's thread, a label, a framed
list of rows, a button, a slider that applies when it rests, a question and an error message. Importing this module
loads GTK – text modes of the tools must not import it."""
import threading

import gi

gi.require_version("Gtk", "3.0")
from gi.repository import GLib, Gtk  # noqa: E402


job_failed = None   # the self-tests: called with the exception of a background job (#268)


def bg(work, done):
    """work() in a background thread, then done(result) in GTK's thread; an exception becomes the result (the window
    never crashes from it). work must not read widgets (GTK is not thread-safe, #175/#257): read them before and
    pass the values in, e.g. lambda on=switch.get_active(): …"""
    def run():
        try:
            res = work()
        except Exception as err:
            res = err
            if job_failed:
                job_failed(err)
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


def debounce(widget, ms, apply, signal="value-changed"):
    """apply(widget) once the widget rests for MS milliseconds: dragging a slider fires for every step, and each
    apply runs a tool (pactl, xrandr …) – the window would stutter. Returns widget."""
    pending = [None]

    def fire():
        pending[0] = None
        apply(widget)
        return False

    def changed(*_a):
        if pending[0]:
            GLib.source_remove(pending[0])
        pending[0] = GLib.timeout_add(ms, fire)
    widget.connect(signal, changed)
    return widget


def ask(parent, text, secondary, cancel, ok, kind=Gtk.MessageType.QUESTION):
    """A modal question with two buttons; True if OK was clicked"""
    d = Gtk.MessageDialog(transient_for=parent, modal=True, message_type=kind, text=text)
    if secondary:
        d.format_secondary_text(secondary)
    d.add_buttons(cancel, Gtk.ResponseType.CANCEL, ok, Gtk.ResponseType.OK)
    try:
        return d.run() == Gtk.ResponseType.OK
    finally:
        d.destroy()


def error(parent, text):
    """A modal message that something did not work, with one OK button"""
    d = Gtk.MessageDialog(transient_for=parent, modal=True, message_type=Gtk.MessageType.WARNING,
                          buttons=Gtk.ButtonsType.OK, text=text)
    d.run()
    d.destroy()


def widget_texts(widget, out=None):
    """What a widget shows (#259): [(kind, text, command)] – the texts of its labels, the entries of its choosers, the
    state of its switches and radio buttons, in tree order. The self-tests write them down, and the verify hook checks
    what the person sees instead of lines of code. A button that starts a program (the Control Center's spawn_button)
    also gives the command: ("button", label, "cmd arg …")"""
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
    elif isinstance(widget, Gtk.RadioButton):
        out.append(("radio", "on" if widget.get_active() else "off", ""))
    elif isinstance(widget, Gtk.Scale):
        out.append(("slider", "", ""))
    if isinstance(widget, Gtk.Container):
        for child in widget.get_children():
            widget_texts(child, out)
    return out
