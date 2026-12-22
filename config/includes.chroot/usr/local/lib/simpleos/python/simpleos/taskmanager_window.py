"""Task Manager – the window (GTK, #217): moved out of run_gui() of bin/simpleos-taskmanager, where it was defined
inside the function. The logic (process list, ending a process, no GTK) stays in the program; run() sets the names
this window uses. Imported only when the window opens."""
import os
import subprocess
import sys
import threading
import time

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
from gi.repository import Gdk, GLib, GObject, Gtk, Pango  # noqa: E402

from simpleos.i18n import _  # noqa: E402

selftest = False   # SIMPLEOS_TM_SELFTEST=1 (run() sets it)
# The program's logic this window uses – run() sets them from bin/simpleos-taskmanager
PROGRAM_NAMES = ("CLK", "CRITICAL", "NCPU", "end_process", "human", "processes")
CLK = CRITICAL = NCPU = end_process = human = processes = None

COLS = ("pid", "name", "user", "cpu", "mem", "cpu_s", "mem_s", "start", "uid")

class Win(Gtk.Window):
    def __init__(self):
        super().__init__(title=_("Task Manager"))
        self.set_default_size(760, 540)
        self.set_icon_name("utilities-system-monitor")
        self.set_position(Gtk.WindowPosition.CENTER)
        hb = Gtk.HeaderBar(show_close_button=True, title=_("Task Manager"))
        self.set_titlebar(hb)
        self.hb = hb
        self.prev = {}          # pid -> (ticks, time) for the CPU share
        self.rows = {}          # pid -> Gtk.TreeRowReference
        self.busy = set()       # pids that are being ended right now
        self.all_users = False

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8, margin=12)
        top = Gtk.Box(spacing=8)
        self.search = Gtk.SearchEntry(placeholder_text=_("Search processes"))
        self.search.connect("search-changed", lambda *_: self.filter.refilter())
        top.pack_start(self.search, True, True, 0)
        allu = Gtk.CheckButton(label=_("All users"))
        allu.connect("toggled", self.on_all_users)
        top.pack_start(allu, False, False, 0)
        box.pack_start(top, False, False, 0)

        # pid, name, user, CPU (sort value), memory (sort value), CPU text, memory text, start, uid
        # start (ticks since boot) 64 bit: in a 32-bit column it overflowed after ~248 days of uptime
        # (OverflowError, the list froze)
        self.store = Gtk.ListStore(int, str, str, float, float, str, str, GObject.TYPE_INT64, int)
        self.filter = self.store.filter_new()
        self.filter.set_visible_func(self.visible)
        self.sorted = Gtk.TreeModelSort(model=self.filter)
        self.sorted.set_sort_column_id(3, Gtk.SortType.DESCENDING)
        self.view = Gtk.TreeView(model=self.sorted)
        # Fixed widths for the numbers, only Name stretches (and gives way): with all columns sized by their content
        # the list came out wider than the window and the Memory column was cut off
        for title, col, sort, xalign, expand, width in ((_("Name"), 1, 1, 0.0, True, 0), ("PID", 0, 0, 1.0, False, 70),
                                                        (_("User"), 2, 2, 0.0, False, 100), ("CPU", 5, 3, 1.0, False, 80),
                                                        (_("Memory"), 6, 4, 1.0, False, 100)):
            r = Gtk.CellRendererText(xalign=xalign)
            c = Gtk.TreeViewColumn(title, r, text=col)
            c.set_sort_column_id(sort)
            c.set_expand(expand)
            c.set_resizable(True)
            if expand:
                r.set_property("ellipsize", Pango.EllipsizeMode.END)
                c.set_min_width(120)
            else:
                r.set_property("ellipsize", Pango.EllipsizeMode.END)
                c.set_sizing(Gtk.TreeViewColumnSizing.FIXED)
                c.set_fixed_width(width)
            self.view.append_column(c)
        self.view.connect("button-press-event", self.on_button)
        self.view.connect("key-press-event", self.on_key)
        self.view.get_selection().connect("changed", lambda *_: self.update_button())
        sw = Gtk.ScrolledWindow()
        # No horizontal scrolling: the view takes the window's width and the Name column gives way – otherwise
        # a long process name made the list wider than the window and cut off the Memory column
        sw.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        sw.add(self.view)
        box.pack_start(sw, True, True, 0)

        bottom = Gtk.Box(spacing=8)
        self.status = Gtk.Label(xalign=0)
        self.status.get_style_context().add_class("dim-label")
        bottom.pack_start(self.status, True, True, 0)
        self.end_btn = Gtk.Button(label=_("End task"))
        self.end_btn.get_style_context().add_class("destructive-action")
        self.end_btn.connect("clicked", lambda *_: self.end_selected())
        bottom.pack_end(self.end_btn, False, False, 0)
        box.pack_start(bottom, False, False, 0)
        self.add(box)

        self.iconified = False
        self.connect("window-state-event", self.on_state)
        self.refresh()
        GLib.timeout_add(2000, self.tick)
        self.update_button()

    def on_state(self, _w, event):
        """Minimized: no reading of /proc every 2 s (#217); back on screen: read at once"""
        was, self.iconified = self.iconified, bool(event.new_window_state & Gdk.WindowState.ICONIFIED)
        if was and not self.iconified:
            self.refresh()
        return False

    def tick(self):
        if not self.iconified:
            self.refresh()
        return True

    # -------- List
    def visible(self, model, it, _data):
        q = self.search.get_text().strip().lower()
        return not q or q in model[it][1].lower() or q == str(model[it][0])

    def on_all_users(self, b):
        self.all_users = b.get_active()
        self.refresh()

    def refresh(self):
        now = time.monotonic()
        procs = processes(self.all_users)
        seen = set()
        total_cpu = 0.0
        for p in procs:
            pid = p["pid"]
            seen.add(pid)
            last = self.prev.get(pid)
            cpu = 0.0
            if last and last[2] == p["start"] and now > last[1]:
                cpu = max(0.0, (p["ticks"] - last[0]) / CLK / (now - last[1]) / NCPU * 100)
            self.prev[pid] = (p["ticks"], now, p["start"])
            total_cpu += cpu
            name = p["name"] + (_(" – ending…") if pid in self.busy else "")
            vals = (pid, name, p["user"], cpu, float(p["rss"]), f"{cpu:.1f} %", human(p["rss"]), p["start"],
                    p["uid"])
            ref = self.rows.get(pid)
            if ref and ref.valid() and self.store[ref.get_path()][7] != p["start"]:
                self.remove_row(pid)  # the PID now belongs to another process
                ref = None
            if ref and ref.valid():
                it = self.store.get_iter(ref.get_path())
                self.store.set(it, list(range(len(COLS))), list(vals))
            else:
                it = self.store.append(list(vals))
                self.rows[pid] = Gtk.TreeRowReference.new(self.store, self.store.get_path(it))
        for pid in [pid for pid in self.rows if pid not in seen]:
            self.remove_row(pid)
        for pid in [pid for pid in self.prev if pid not in seen]:
            del self.prev[pid]
        mem = self.meminfo()
        self.hb.set_subtitle(_('{count} processes · CPU {total_cpu:.0f} %').format(count=len(procs), total_cpu=total_cpu) + (_(' · Memory {mem}').format(mem=mem) if mem else ""))
        self.update_button()
        return True

    def remove_row(self, pid):
        ref = self.rows.pop(pid, None)
        if ref and ref.valid():
            self.store.remove(self.store.get_iter(ref.get_path()))

    @staticmethod
    def meminfo():
        try:
            with open("/proc/meminfo") as f:
                m = {l.split(":")[0]: int(l.split()[1]) * 1024 for l in f}
            return _('{used} of {total}').format(used=human(m['MemTotal'] - m['MemAvailable']), total=human(m['MemTotal']))
        except (OSError, KeyError, ValueError, IndexError):
            return ""

    # -------- Selection / ending
    def selected(self):
        model, it = self.view.get_selection().get_selected()
        if not it:
            return None
        row = model[it]
        return {"pid": row[0], "name": row[1].replace(" – ending…", ""), "start": row[7], "uid": row[8]}

    def update_button(self):
        sel = self.selected()
        self.end_btn.set_sensitive(bool(sel) and sel["pid"] not in self.busy)

    def select_neighbour(self):
        """Move the selection to the next (otherwise previous) row before removing."""
        model, it = self.view.get_selection().get_selected()
        if not it:
            return
        nxt = model.iter_next(it) or model.iter_previous(it)
        if nxt:
            self.view.get_selection().select_iter(nxt)
            self.view.scroll_to_cell(model.get_path(nxt), None, False, 0, 0)

    def on_key(self, _w, ev):
        if ev.keyval == Gdk.KEY_Delete:
            self.end_selected()
            return True
        return False

    def on_button(self, view, ev):
        if ev.type == Gdk.EventType.BUTTON_PRESS and ev.button == 3:
            hit = view.get_path_at_pos(int(ev.x), int(ev.y))
            if hit:
                view.get_selection().select_path(hit[0])
                menu = Gtk.Menu()
                item = Gtk.MenuItem(label=_("End task"))
                item.connect("activate", lambda *_: self.end_selected())
                menu.append(item)
                menu.show_all()
                menu.popup_at_pointer(ev)
            return True
        return False

    def end_selected(self):
        sel = self.selected()
        if not sel or sel["pid"] in self.busy:
            return
        if sel["pid"] <= 1:
            self.status.set_text(_("This process can't be ended."))
            return
        if sel["name"] in CRITICAL or sel["pid"] == os.getppid():
            d = Gtk.MessageDialog(transient_for=self, modal=True, message_type=Gtk.MessageType.WARNING,
                                  buttons=Gtk.ButtonsType.OK_CANCEL, text=_('End {process}?').format(process=sel['name']))
            d.format_secondary_text(_("It is part of the desktop or the system. Ending it can close your session "
                                    "or stop the network or sound."))
            ok = d.run() == Gtk.ResponseType.OK
            d.destroy()
            if not ok:
                return
        self.busy.add(sel["pid"])
        self.select_neighbour()
        self.status.set_text(_('Ending {process}…').format(process=sel['name']))
        self.refresh()

        def after_signal():
            GLib.idle_add(lambda: self.refresh() and False)    # once: refresh() returns True for its timer

        def work():
            res = end_process(sel["pid"], sel["start"], on_signal=after_signal)
            GLib.idle_add(self.finished, sel, res)

        threading.Thread(target=work, daemon=True).start()

    def finished(self, sel, res):
        self.busy.discard(sel["pid"])
        text = {"terminated": _('{process} was closed.').format(process=sel['name']),
                "killed": _('{process} did not respond and was forced to close.').format(process=sel['name']),
                "gone": _('{process} had already closed.').format(process=sel['name']),
                "denied": _('{process} was not ended – no password entered.').format(process=sel['name']),
                "failed": _('{process} could not be ended.').format(process=sel['name'])}[res]
        self.status.set_text(text)
        if res in ("terminated", "killed", "gone"):
            self.remove_row(sel["pid"])
        self.refresh()
        if selftest:
            self.selftest_results.append((sel["pid"], res))
        return False


def run(program, test=False):
    """The window; program = the simpleos-taskmanager module (its logic); test: the self-test"""
    global selftest
    selftest = test
    globals().update({name: getattr(program, name) for name in PROGRAM_NAMES})
    win = Win()
    win.connect("destroy", Gtk.main_quit)
    win.show_all()

    if selftest:
        return selftest_run(win)
    Gtk.main()
    return 0


def selftest_run(win):
    """End two test processes – one reacts to SIGTERM, one ignores it (SIGKILL after 1.5 s)."""
    # absolute paths: in the verify hook a sleep dummy that ends immediately is first in PATH
    # a process started after ~248 days of uptime: its start (ticks since boot) is past 2^31 – a 32-bit column
    # overflowed (OverflowError: the list stayed empty)
    it = win.store.append([1, "x", "", 0.0, 0.0, "", "", 2**31 + 5, 0])
    if win.store[it][7] != 2**31 + 5:
        print("selftest: start time not stored in 64 bits", file=sys.stderr)
        return 1
    win.store.remove(it)
    soft = subprocess.Popen(["/bin/sleep", "300"])
    hard = subprocess.Popen(["/bin/sh", "-c", "trap '' TERM; while :; do /bin/sleep 0.2; done"])
    time.sleep(0.3)
    win.selftest_results = []
    reads, read_list = [0], processes

    def counted(*args):
        reads[0] += 1
        return read_list(*args)

    globals()["processes"] = counted
    state = {"rc": 1, "phase": 0, "t": time.monotonic(), "clicks": 0}
    for p in (soft, hard):
        threading.Thread(target=p.wait, daemon=True).start()  # collect zombies

    def select(pid):
        win.refresh()
        model = win.view.get_model()
        it = model.get_iter_first()
        while it:
            if model[it][0] == pid:
                win.view.get_selection().select_iter(it)
                return True
            it = model.iter_next(it)
        return False

    def step():
        ph = state["phase"]
        if ph in (0, 2):
            pid = soft.pid if ph == 0 else hard.pid
            if not select(pid):
                print(f"selftest: PID {pid} not in the list", file=sys.stderr)
                Gtk.main_quit()
                return False
            state["sel_before"] = pid
            win.end_btn.clicked()  # exactly ONE click
            state["clicks"] += 1
            sel = win.selected()
            if sel and sel["pid"] == pid:
                print("selftest: the selection stayed on the ended process", file=sys.stderr)
                Gtk.main_quit()
                return False
            state["phase"] += 1
            state["t"] = time.monotonic()
            return True
        if ph in (1, 3):
            pid = soft.pid if ph == 1 else hard.pid
            done = any(p == pid for p, _ in win.selftest_results)
            if done:
                in_list = pid in win.rows
                res = dict(win.selftest_results)[pid]
                want = "terminated" if ph == 1 else "killed"
                if in_list or res != want:
                    print(f"selftest: PID {pid}: {res} (expected {want}), still in the list: {in_list}",
                          file=sys.stderr)
                    Gtk.main_quit()
                    return False
                state["phase"] += 1
                state["t"], state["reads"] = time.monotonic(), reads[0]
                return True
            if time.monotonic() - state["t"] > 6:
                print(f"selftest: PID {pid} not ended after 6 s", file=sys.stderr)
                Gtk.main_quit()
                return False
            return True
        if ph == 4:     # afterwards only the timer reads the list (every 2 s) – it once went on without a pause, 100 % CPU
            if time.monotonic() - state["t"] < 1.5:
                return True
            if reads[0] - state["reads"] > 3:
                print(f"selftest: the list was read {reads[0] - state['reads']} times in 1.5 s after ending a process",
                      file=sys.stderr)
            else:
                state["rc"] = 0
            Gtk.main_quit()
        return False

    GLib.timeout_add(300, step)
    Gtk.main()
    for p in (soft, hard):
        if p.poll() is None:
            p.kill()
    if state["rc"] == 0:
        print("selftest: OK (SIGTERM process ended, SIGTERM-ignoring one via SIGKILL, one click each)")
    return state["rc"]
