"""Progress window – the window (GTK, #217): moved out of run_window() of bin/simpleos-progress, where it was defined
inside the function. Reading the lines (simpleos.progress_protocol), the colors and the drawing (paint(), no window
needed) stay in the program; run() sets what this window uses. Imported only when a window is shown (not with
--notify or without a display)."""
import time

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
from gi.repository import Gdk, GLib, Gtk  # noqa: E402

# set by run(): the command line, the state of the lines, their source, the colors, the hint and the window height
args = st = src = pal = hint = H = None
# The program's functions and constants this window uses – run() sets them from bin/simpleos-progress
PROGRAM_NAMES = ("STROKE", "W", "alive", "clock", "height", "layout_geometry", "paint")
STROKE = W = alive = clock = height = layout_geometry = paint = None

class Win(Gtk.Window):
    def __init__(self):
        super().__init__(title=args.app)
        self.set_default_size(W, H)
        self.set_size_request(W, H)
        self.set_resizable(False)
        self.set_decorated(False)
        self.set_app_paintable(True)
        self.set_keep_above(True)
        self.set_icon_name(args.icon_name)
        self.set_position(Gtk.WindowPosition.CENTER)
        self.set_type_hint(Gdk.WindowTypeHint.DIALOG)
        screen = self.get_screen()
        visual = screen.get_rgba_visual()
        self.rounded = visual is not None and screen.is_composited()
        if visual is not None:
            self.set_visual(visual)
        self.add_events(Gdk.EventMask.BUTTON_PRESS_MASK | Gdk.EventMask.POINTER_MOTION_MASK)
        self.connect("draw", self.on_draw)
        self.connect("button-press-event", self.on_press)
        self.connect("motion-notify-event", self.on_motion)
        self.connect("key-press-event", self.on_key)
        self.connect("delete-event", self.on_hide)
        self.t0 = self.last = time.monotonic()
        self.op_start = None
        self.shown_pct = st.pct
        self.done_at = None
        self.hidden_by_user = self.hover_close = False
        self.drawn = None               # the view the whole window was last drawn with
        self.deadline = self.t0 + args.timeout if args.timeout else None
        GLib.timeout_add(100, self.poll)
        # own timer instead of add_tick_callback: if the compositor delivers no frames, it would stand still.
        # 30 frames per second are plenty for a slim arc and a bar (60 doubled the CPU load while installing)
        GLib.timeout_add(33, self.tick)
        if not args.follow:
            self.start()

    def start(self):
        self.op_start = time.monotonic()
        self.show_all()
        self.present()

    def in_close(self, ev):
        x, y, w, h = layout_geometry({})["close"]
        return x <= ev.x <= x + w and y <= ev.y <= y + h

    def on_press(self, _w, ev):
        if self.in_close(ev):
            return self.on_hide()
        if ev.button == 1:
            self.begin_move_drag(ev.button, int(ev.x_root), int(ev.y_root), ev.time)
        return True

    def on_motion(self, _w, ev):
        if self.in_close(ev) != self.hover_close:
            self.hover_close = not self.hover_close
            self.queue_draw()

    def on_key(self, _w, ev):
        return self.on_hide() if ev.keyval == Gdk.KEY_Escape else False

    def on_hide(self, *_):
        self.hidden_by_user = True  # the operation keeps running; the result notification comes from the caller
        self.hide()
        return True

    def poll(self):
        for line in src.lines():
            st.feed(line)
        if src.eof and st.exit is None:
            st.exit = 0
        if st.started and self.op_start is None and st.exit is None:
            self.start()
        if st.exit is not None:
            if self.op_start is None or self.hidden_by_user or st.exit != 0:
                Gtk.main_quit()
            elif self.done_at is None:
                self.done_at = time.monotonic()
                GLib.timeout_add(900, Gtk.main_quit)
            return False
        if not alive(args.pid) or (self.deadline and time.monotonic() > self.deadline):
            Gtk.main_quit()
            return False
        return True

    def tick(self):
        now = time.monotonic()
        dt, self.last = min(0.1, now - self.last), now
        target = 100.0 if self.done_at else st.pct
        if target is None:
            self.shown_pct = None
        else:
            cur = self.shown_pct if self.shown_pct is not None else 0.0
            self.shown_pct = cur + (target - cur) * min(1.0, dt * 6)
        if not self.get_visible():   # nothing to draw while hidden (Esc / ×)
            return True
        if self.view() != self.drawn:
            self.queue_draw()        # a text, the bar or the close field changed: everything
            return True
        # otherwise only what moves by itself – the arc, the swinging block (#217: the whole window 30 times a
        # second for the whole update, while apt and dpkg want the same old CPU)
        geo = layout_geometry({})
        cx, cy, r = geo["spin"]
        m = r + STROKE
        self.queue_draw_area(cx - m, cy - m, 2 * m, 2 * m)
        if self.drawn["pct"] is None and not self.drawn["done"]:
            bx, by, bw, bh = geo["bar"]
            self.queue_draw_area(bx - 1, by - 1, bw + 2, bh + 2)
        return True

    def view(self):
        done = st.done_text or args.done
        return {"title": done if self.done_at and done else st.title, "message": st.message,
                # a tenth of a percent is less than half a pixel – the gliding bar stops redrawing once it is there
                "pct": None if self.shown_pct is None else round(self.shown_pct, 1), "done": bool(self.done_at),
                "remaining": st.remaining,
                "elapsed": clock(time.monotonic() - self.op_start) if self.op_start and src.active else "",
                "hint": (st.hint if st.hint is not None else hint) if hint else "",
                "rounded": self.rounded, "hover_close": self.hover_close}

    def on_draw(self, _w, cr):
        view = self.view()
        paint(cr, view, pal, time.monotonic() - self.t0)
        x1, y1, x2, y2 = cr.clip_extents()
        if x1 <= 0 and y1 <= 0 and x2 >= W and y2 >= height(view):
            self.drawn = view            # the whole window shows this view now
        return True


def run(program, arguments, state, source):
    """The window; program = the simpleos-progress module"""
    global args, st, src, pal, hint, H
    globals().update({name: getattr(program, name) for name in PROGRAM_NAMES})
    args, st, src = arguments, state, source
    pal = program.theme()
    hint = args.hint or ""
    H = program.height({"hint": hint})
    win = Win()
    win.connect("destroy", Gtk.main_quit)
    Gtk.main()
