"""Camera – the window (GTK, GStreamer; #217): moved out of main() of bin/simpleos-camera, where it was defined inside
the function. The logic (folders, file names, camera names, caps, error texts) stays in the program; run() sets the
names this window uses. Imported only after the program found every GStreamer part it needs."""
import os
import subprocess
import sys

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("Pango", "1.0")
gi.require_version("Gst", "1.0")
gi.require_version("GstVideo", "1.0")
from gi.repository import Gdk, GLib, Gst, GstVideo, Gtk, Pango  # noqa: E402,F401

from simpleos.i18n import _  # noqa: E402

selftest = os.environ.get("SIMPLEOS_CAMERA_SELFTEST") == "1"
test_source = os.environ.get("SIMPLEOS_CAMERA_TEST_SOURCE", "")
errors = []   # the self-test's exceptions
# The program's logic this window uses – run() sets them from bin/simpleos-camera
PROGRAM_NAMES = ("MIRROR", "NO_CAMERA", "best_caps", "camera_label", "explain", "numbered", "photo_dir", "photo_path")
MIRROR = NO_CAMERA = best_caps = camera_label = explain = numbered = photo_dir = photo_path = None


class CameraWindow(Gtk.Window):
    def __init__(self):
        super().__init__(title=_("Camera"))
        self.set_default_size(820, 640)
        self.set_icon_name("accessories-camera")
        self.pipeline = self.snap = None
        self.cameras = []          # [(label, path or None, source element description, caps or None)]
        self.current = None
        self.saved = []
        hb = Gtk.HeaderBar(show_close_button=True, title=_("Camera"))
        self.choice = Gtk.ComboBoxText(no_show_all=True)
        self.choice_handler = self.choice.connect("changed", lambda c: self.start(c.get_active_id()))
        hb.pack_start(self.choice)
        self.set_titlebar(hb)

        self.stack = Gtk.Stack(transition_type=Gtk.StackTransitionType.CROSSFADE)
        self.overlay = Gtk.Overlay()
        self.view_box = Gtk.Box()
        self.overlay.add(self.view_box)
        self.flash = Gtk.Box(no_show_all=True)       # white for a moment when a photo is taken
        css = Gtk.CssProvider()
        css.load_from_data(b".simpleos-flash { background-color: rgba(255, 255, 255, 0.85); }")
        self.flash.get_style_context().add_provider(css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        self.flash.get_style_context().add_class("simpleos-flash")
        self.overlay.add_overlay(self.flash)
        self.stack.add_named(self.overlay, "view")
        msg = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12, valign=Gtk.Align.CENTER, margin=40)
        msg.pack_start(Gtk.Image.new_from_icon_name("camera-web-symbolic", Gtk.IconSize.DIALOG), False, False, 0)
        self.msg_title = Gtk.Label()
        self.msg_text = Gtk.Label(wrap=True, justify=Gtk.Justification.CENTER, max_width_chars=60)
        self.msg_text.get_style_context().add_class("dim-label")
        msg.pack_start(self.msg_title, False, False, 0)
        msg.pack_start(self.msg_text, False, False, 0)
        # after "in use": close the other app, then try again here (no restart of the window)
        self.retry = Gtk.Button(label=_("Try Again"), halign=Gtk.Align.CENTER, no_show_all=True)
        self.retry.connect("clicked", lambda *_: self.start(self.current))
        msg.pack_start(self.retry, False, False, 6)
        self.stack.add_named(msg, "message")

        bar = Gtk.Box(spacing=12, margin=12)
        self.status = Gtk.Label(xalign=0, ellipsize=Pango.EllipsizeMode.END)
        self.status.get_style_context().add_class("dim-label")
        self.shutter = Gtk.Button(label=_("Take Photo"), image=Gtk.Image.new_from_icon_name(
            "camera-photo-symbolic", Gtk.IconSize.BUTTON), always_show_image=True)
        self.shutter.get_style_context().add_class("suggested-action")
        self.shutter.connect("clicked", lambda *_: self.take_photo())
        folder = Gtk.Button(label=_("Open Folder"))
        folder.connect("clicked", lambda *_: self.open_folder())
        bar.pack_start(self.status, True, True, 0)
        bar.set_center_widget(self.shutter)
        bar.pack_end(folder, False, False, 0)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        box.pack_start(self.stack, True, True, 0)
        box.pack_start(Gtk.Separator(), False, False, 0)
        box.pack_start(bar, False, False, 0)
        self.add(box)
        self.connect("key-press-event", self.on_key)
        self.connect("destroy", lambda *_: (self.stop(), Gtk.main_quit()))

        self.monitor = None
        if not test_source:
            self.monitor = Gst.DeviceMonitor()
            self.monitor.add_filter("Video/Source", None)
            self.monitor.get_bus().add_watch(GLib.PRIORITY_DEFAULT, self.on_device_event)
            self.monitor.start()
        self.show_all()
        self.refresh_cameras()

    # ---------------------------------------------------------------- cameras
    def list_cameras(self):
        if test_source:
            return [(_("Test camera"), None, test_source, None)]
        found, seen = [], set()
        for dev in self.monitor.get_devices() or []:
            props = dev.get_properties()
            path = None
            for key in ("api.v4l2.path", "device.path"):
                if props and props.has_field(key):
                    path = props.get_string(key)
                    break
            if not path or not path.startswith("/dev/video") or path in seen:
                continue
            seen.add(path)
            caps = dev.get_caps()
            structs = [caps.get_structure(i).to_string() for i in range(caps.get_size())] if caps else []
            found.append((camera_label(dev.get_display_name()), path, f"v4l2src device={path}", best_caps(structs)))
        found.sort()
        return [(lab, *rest) for lab, (_l, *rest) in zip(numbered([f[0] for f in found]), found)]

    def refresh_cameras(self):
        self.cameras = self.list_cameras()
        self.choice.handler_block(self.choice_handler)
        self.choice.remove_all()
        for label, path, src, _caps in self.cameras:
            self.choice.append(src, label)
        self.choice.set_visible(len(self.cameras) > 1)
        self.choice.handler_unblock(self.choice_handler)
        ids = [c[2] for c in self.cameras]
        if not ids:
            self.stop()
            return self.message(*NO_CAMERA)
        if self.current not in ids or not self.pipeline:
            self.start(ids[0])
        else:
            self.choice.handler_block(self.choice_handler)
            self.choice.set_active_id(self.current)
            self.choice.handler_unblock(self.choice_handler)

    def on_device_event(self, _bus, message):
        if message.type in (Gst.MessageType.DEVICE_ADDED, Gst.MessageType.DEVICE_REMOVED):
            GLib.timeout_add(300, lambda: (self.refresh_cameras(), False)[1])
        return True

    # ---------------------------------------------------------------- picture
    def message(self, title, text):
        self.msg_title.set_markup(f"<span size='large' weight='bold'>{GLib.markup_escape_text(title)}</span>")
        self.msg_text.set_text(text)
        self.retry.set_visible((title, text) != NO_CAMERA and any(c[2] == self.current for c in self.cameras))
        self.stack.set_visible_child_name("message")
        self.shutter.set_sensitive(False)

    def stop(self):
        if self.pipeline:
            self.pipeline.set_state(Gst.State.NULL)
            self.pipeline.get_bus().remove_signal_watch()
        self.pipeline = self.snap = None
        for child in self.view_box.get_children():
            self.view_box.remove(child)

    def start(self, src):
        cam = next((c for c in self.cameras if c[2] == src), None)
        if not cam:
            return
        self.stop()
        self.current = src
        self.choice.handler_block(self.choice_handler)
        self.choice.set_active_id(src)
        self.choice.handler_unblock(self.choice_handler)
        caps = f" ! {cam[3]}" if cam[3] else ""
        desc = (f"{src}{caps} ! decodebin ! videoconvert ! tee name=t "
                f"t. ! queue ! {MIRROR} ! videoconvert ! gtksink name=view sync=false "
                "t. ! queue leaky=downstream max-size-buffers=1 ! videoconvert ! appsink name=snap max-buffers=1 "
                "drop=true sync=false")
        try:
            self.pipeline = Gst.parse_launch(desc)
        except GLib.Error as err:
            return self.message(*explain(err.message))
        self.snap = self.pipeline.get_by_name("snap")
        widget = self.pipeline.get_by_name("view").props.widget
        self.view_box.pack_start(widget, True, True, 0)
        widget.show()
        bus = self.pipeline.get_bus()
        bus.add_signal_watch()
        bus.connect("message::error", self.on_error)
        self.stack.set_visible_child_name("view")
        self.shutter.set_sensitive(True)
        if self.pipeline.set_state(Gst.State.PLAYING) == Gst.StateChangeReturn.FAILURE:
            self.message(*explain("could not start"))

    def on_error(self, _bus, message):
        err, debug = message.parse_error()
        print(f"simpleos-camera: {err.message} ({debug})", file=sys.stderr)
        rq = Gst.ResourceError.quark()
        kind = ("busy" if err.matches(rq, Gst.ResourceError.BUSY) else
                "denied" if err.matches(rq, Gst.ResourceError.NOT_AUTHORIZED) else
                "gone" if err.matches(rq, Gst.ResourceError.NOT_FOUND) else "")
        self.stop()
        self.message(*explain(err.message, debug or "", kind))

    def take_photo(self):
        """The newest frame (not mirrored) as JPEG to Pictures/Camera; False if there was none"""
        sample = self.snap.emit("try-pull-sample", Gst.SECOND // 2) if self.snap else None
        if not sample:
            self.status.set_text(_("No picture yet – try again in a moment."))
            return False
        try:
            jpeg = GstVideo.video_convert_sample(sample, Gst.Caps.from_string("image/jpeg"), Gst.SECOND)
            ok, info = jpeg.get_buffer().map(Gst.MapFlags.READ)
            data = bytes(info.data) if ok else b""
            if ok:
                jpeg.get_buffer().unmap(info)
            if not data:      # never an empty file that says "Saved" (#116)
                raise OSError(_("the picture could not be read from the camera"))
            folder = photo_dir()
            folder.mkdir(parents=True, exist_ok=True)
            path = photo_path(folder)
            path.write_bytes(data)
        except (GLib.Error, OSError) as err:
            self.status.set_text(_('The photo could not be saved: {error}').format(error=getattr(err, 'message', err)))
            return False
        self.saved.append(path)
        self.status.set_text(_('Saved to {parent}/{folder}: {file}').format(parent=folder.parent.name,
                                                                             folder=folder.name, file=path.name))
        self.flash.show()
        GLib.timeout_add(120, lambda: (self.flash.hide(), False)[1])
        return True

    def open_folder(self):
        folder = photo_dir()
        folder.mkdir(parents=True, exist_ok=True)
        try:
            subprocess.Popen(["xdg-open", str(folder)], start_new_session=True,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except OSError:
            self.status.set_text(_('Your photos are in {folder}').format(folder=folder))

    def on_key(self, _w, event):
        if event.keyval in (Gdk.KEY_space, Gdk.KEY_Return, Gdk.KEY_KP_Enter) and self.shutter.get_sensitive():
            self.take_photo()
            return True
        return False


def run(program):
    """The window; program = the simpleos-camera module (its logic)"""
    globals().update({name: getattr(program, name) for name in PROGRAM_NAMES})
    if selftest:
        def hook(etype, value, tb):
            errors.append(value)
            sys.__excepthook__(etype, value, tb)
        sys.excepthook = hook
    win = CameraWindow()
    if selftest:
        def snap():
            if win.pipeline:
                win.take_photo()
                empty_photo()
            return False

        def empty_photo():
            """#116: a picture that converts to no bytes is no photo – no file, no "Saved" """
            global GstVideo
            real, saved = GstVideo, list(win.saved)

            class Empty:
                @staticmethod
                def video_convert_sample(*_a):
                    return Gst.Sample.new(Gst.Buffer.new(), None, None, None)
            GstVideo = Empty
            try:
                ok = win.take_photo()
            finally:
                GstVideo = real
            if ok or win.saved != saved or not win.status.get_text().startswith(
                    _('The photo could not be saved: {error}').split("{")[0]):
                errors.append(RuntimeError("an empty picture was saved as a photo"))
                print("simpleos-camera: self-test: an empty picture was saved (#116)", file=sys.stderr)

        def end():
            if win.pipeline and not any(p.is_file() and p.stat().st_size > 1000 for p in win.saved):
                errors.append(RuntimeError("camera shown, but no photo saved"))
                print("simpleos-camera: self-test: no photo saved", file=sys.stderr)
            win.destroy()
            return False
        GLib.timeout_add(2500, snap)
        GLib.timeout_add(5000, end)
    Gtk.main()
    if errors:
        print(f"simpleos-camera: {len(errors)} error(s) in self-test", file=sys.stderr)
        return 1
    return 0
