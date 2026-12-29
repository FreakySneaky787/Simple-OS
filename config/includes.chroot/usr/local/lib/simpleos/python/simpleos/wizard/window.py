"""Setup Wizard – the window: its pages, the navigation, running the helper (GTK, #202). What it offers and what is
there: simpleos.wizard.state."""
import os
import sys
import threading
from pathlib import Path

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GdkPixbuf", "2.0")
from gi.repository import Gdk, GdkPixbuf, GLib, Gtk  # noqa: E402

from simpleos.i18n import _  # noqa: E402
from simpleos.gtkui import widget_texts  # noqa: E402
from simpleos.paths import config_dir, wizard_done  # noqa: E402
from simpleos import palette  # noqa: E402
from simpleos import components  # noqa: E402
from simpleos.progress import follow, time_left  # noqa: E402
from simpleos.progress_protocol import State  # noqa: E402
# In the shared module, also used by the Control Center's Wi-Fi page (#199)
from simpleos.network import connect_wifi, network_state, network_view, nmcli, saved_networks, wifi_networks  # noqa: E402
from simpleos.wizard.state import (ACCENTS, COMPONENTS, DRYRUN, EXTRAS_PAGE, HELPER,  # noqa: E402
                                   NETWORK_PAGE, OFFICE, OFFICE_MENU, STEPS, accent_rules, component_installed,
                                   browser_options, current_browser,
                                   current_office, current_theme, failure_text, is_installed, removes_firefox, run,
                                   system_changes, system_info)

CONFIG_DIR = config_dir()
FLAG = wizard_done()

# Wrapped labels never wider than the fixed 760 px window – without a limit GTK asks for a label's full width in one
# line, and a longer translation (German) made the window grow
WRAP_CHARS = 70

# The wizard shows the mode and accent you pick right away (#158: it stayed dark after choosing "Light"): Catppuccin
# Mocha (dark) or Latte (light) colors, Latte's stronger accents on the light background
CSS = """
window.simpleos { background-color: @BASE@; }
.simpleos label { color: @TEXT@; }
.simpleos .title { font-size: 20pt; font-weight: 700; }
.simpleos .subtitle, .simpleos .dim { color: @SUB@; }
.simpleos .step { color: @OVERLAY@; font-weight: 600; }
.simpleos .step.active { color: @ACCENT@; }
.simpleos .card { background-color: @MANTLE@; border: 1px solid @SURFACE@; border-radius: 12px; padding: 16px 20px; }
.simpleos .key { color: @ACCENT@; font-weight: 600; }
.simpleos .option-name { font-weight: 600; }
.simpleos .swatch { min-width: 34px; min-height: 34px; padding: 0; border-radius: 17px;
                    border: 3px solid @BASE@; background-image: none; box-shadow: none; }
.simpleos .swatch:checked { border-color: @TEXT@; }
.simpleos button.suggested-action { background-image: none; background-color: @ACCENT@;
                                   border-color: @ACCENT@; color: @ONACCENT@; font-weight: 600; }
.simpleos button.suggested-action label { color: @ONACCENT@; }
/* #196: while installing, the buttons are insensitive – show it (the label colors above hid the grey) */
.simpleos button:disabled { opacity: 0.4; }
.simpleos .footer { border-top: 1px solid @SURFACE@; padding: 12px 20px; background-color: @MANTLE@; }
.simpleos .online { color: @ONLINE@; }
.simpleos .offline { color: @OFFLINE@; }
.simpleos list { background-color: @MANTLE@; }
.simpleos list row { padding: 8px 10px; }
.simpleos list row:selected { background-color: @SURFACE@; }
"""
PALETTES = {
    "dark": {"BASE": "#1e1e2e", "MANTLE": "#181825", "SURFACE": "#313244", "TEXT": "#cdd6f4", "SUB": "#a6adc8",
             "OVERLAY": "#6c7086", "ONACCENT": "#11111b", "ONLINE": "#a6e3a1", "OFFLINE": "#fab387"},
    "light": {"BASE": "#eff1f5", "MANTLE": "#e6e9ef", "SURFACE": "#ccd0da", "TEXT": "#4c4f69", "SUB": "#6c6f85",
              "OVERLAY": "#8c8fa1", "ONACCENT": "#ffffff", "ONLINE": "#40a02b", "OFFLINE": "#fe640b"},
}
LATTE_ACCENTS = {key: latte for key, (_mocha, latte) in palette.ACCENTS.items()}


# ------------------------------------------------------------------ Window
def install_status(desktop_id):
    return _("installed") if is_installed(desktop_id) else _("will be installed")


class Wizard(Gtk.Window):
    def __init__(self):
        super().__init__(title=_("Simple OS Setup"))
        self.set_default_size(760, 540)
        self.set_resizable(False)
        self.set_position(Gtk.WindowPosition.CENTER)
        self.set_icon_name("preferences-desktop")
        self.get_style_context().add_class("simpleos")
        self.connect("destroy", Gtk.main_quit)
        self.connect("delete-event", lambda *_: self.busy)  # do not close during the installation

        theme = current_theme()
        self.browser = current_browser()
        # #250: Firefox is removed only when the browser is changed in this run – someone who opens the wizard again
        # (accent colour, Extras) with Chromium already the default must not lose Firefox by clicking through
        self.initial_browser = self.browser
        self.mode = theme["mode"] if theme["mode"] in ("dark", "light") else "dark"
        self.accent = theme["accent"] if theme["accent"] in dict(ACCENTS) else "blue"
        self.office = current_office()
        self.components = {key: False for key, *_ in COMPONENTS}   # what to add (#126) – never preselected
        self.online = True
        self.open_store = False
        self.busy = False

        # above the account's gtk.css (PRIORITY_USER), which has the accent of before: opened again, the preview of another
        # accent kept the old one (#287)
        self.css = Gtk.CssProvider()
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(), self.css, Gtk.STYLE_PROVIDER_PRIORITY_USER + 2)
        # radio buttons, switches, progress bar in the accent (gtk-accent's rules, below the wizard's own)
        self.accent_css = Gtk.CssProvider()
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(), self.accent_css, Gtk.STYLE_PROVIDER_PRIORITY_USER + 1)
        self.accent_rules = {}     # (accent, mode) -> gtk-accent's CSS rules (#202)
        self.apply_css(wait=True)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.add(root)

        # Step indicator
        steps = Gtk.Box(spacing=20, halign=Gtk.Align.CENTER, margin_top=18, margin_bottom=6)
        self.step_labels = []
        for i, name in enumerate(STEPS):
            label = Gtk.Label(label=f"{i + 1}  {_(name)}")
            label.get_style_context().add_class("step")
            steps.pack_start(label, False, False, 0)
            self.step_labels.append(label)
        root.pack_start(steps, False, False, 0)

        self.stack = Gtk.Stack(transition_type=Gtk.StackTransitionType.SLIDE_LEFT_RIGHT,
                               transition_duration=220)
        for page in (self.page_welcome(), self.page_network(), self.page_browser(), self.page_appearance(),
                     self.page_office(), self.page_components(), self.page_apps()):
            self.stack.add(page)
        self.progress_page = self.page_progress()  # not in STEPS: only after "Finish"
        self.stack.add(self.progress_page)
        root.pack_start(self.stack, True, True, 0)

        # Footer
        footer = Gtk.Box(spacing=8)
        footer.get_style_context().add_class("footer")
        self.skip_btn = Gtk.Button(label=_("Skip setup"))
        self.skip_btn.set_tooltip_text(_("Keep the defaults and don't show this again"))
        self.skip_btn.connect("clicked", self.on_skip)
        footer.pack_start(self.skip_btn, False, False, 0)
        self.next_btn = Gtk.Button(label=_("Next"))
        self.next_btn.get_style_context().add_class("suggested-action")
        self.next_btn.connect("clicked", self.on_next)
        footer.pack_end(self.next_btn, False, False, 0)
        self.back_btn = Gtk.Button(label=_("Back"))
        self.back_btn.connect("clicked", self.on_back)
        footer.pack_end(self.back_btn, False, False, 0)
        root.pack_end(footer, False, False, 0)

        self.page = 0
        self.skip_network = False  # online at the start -> the Internet step is skipped (#63)
        self.show_all()
        self.update_firefox_note()
        self.go_to(int(os.environ.get("SIMPLEOS_WIZARD_PAGE", "0")))
        self.next_btn.grab_focus()
        threading.Thread(target=lambda: GLib.idle_add(self.network_checked, network_state()), daemon=True).start()

    def network_checked(self, state):
        """Already online (cable, known Wi-Fi)? Then nobody needs the Internet step."""
        if state.get("kind") and self.page != NETWORK_PAGE:
            self.skip_network = True
            self.step_labels[NETWORK_PAGE].set_text(f"{NETWORK_PAGE + 1}  {_(STEPS[NETWORK_PAGE])} \u2714")
            self.step_labels[NETWORK_PAGE].set_tooltip_text(_("You're already online"))
        return False

    # ------------------------------------------------------------ Helpers
    def apply_css(self, wait=False):
        """the chosen mode and accent, live (#158). The app widgets' accent (check boxes, switches – gtk-accent
        recolors Arc's images, 0.5–1.5 s on old hardware) comes once per accent and mode, and after a click in the
        background: the window no longer freezes on every click (#202). wait: at the start, before the window shows."""
        light = self.mode == "light"
        colors = dict(PALETTES["light" if light else "dark"],
                      ACCENT=LATTE_ACCENTS[self.accent] if light else dict(ACCENTS)[self.accent])
        css = CSS
        for key, value in colors.items():
            css = css.replace(f"@{key}@", value)
        self.css.load_from_data(css.encode())
        settings = Gtk.Settings.get_default()
        settings.set_property("gtk-theme-name", "Arc-Lighter" if light else "Arc-Dark")
        settings.set_property("gtk-application-prefer-dark-theme", not light)
        key = (self.accent, self.mode)
        if key in self.accent_rules:
            self.load_accent_rules(key, self.accent_rules[key])
        elif wait:
            self.load_accent_rules(key, accent_rules(*key))
        else:
            threading.Thread(target=lambda: GLib.idle_add(self.load_accent_rules, key, accent_rules(*key)),
                             daemon=True).start()

    def load_accent_rules(self, key, rules):
        """the rules of `key` (accent, mode) – only if that is still the choice (a later click may have come first)"""
        self.accent_rules[key] = rules
        if key == (self.accent, self.mode):
            try:
                self.accent_css.load_from_data(rules.encode())
            except GLib.Error:
                self.accent_css.load_from_data(b"")
        return False

    @staticmethod
    def page_box(title, subtitle):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14,
                      margin_start=48, margin_end=48, margin_top=18, margin_bottom=18)
        t = Gtk.Label(label=title, xalign=0)
        t.get_style_context().add_class("title")
        s = Gtk.Label(label=subtitle, xalign=0, wrap=True, max_width_chars=WRAP_CHARS)
        s.get_style_context().add_class("subtitle")
        box.pack_start(t, False, False, 0)
        box.pack_start(s, False, False, 0)
        return box

    @staticmethod
    def card():
        frame = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        frame.get_style_context().add_class("card")
        return frame

    @staticmethod
    def dim(text):
        label = Gtk.Label(label=text, xalign=0, wrap=True, max_width_chars=WRAP_CHARS)
        label.get_style_context().add_class("dim")
        return label

    # ------------------------------------------------------------ Pages
    def page_welcome(self):
        box = self.page_box(_("Welcome to Simple OS"),
                            _("Let's set up a few things. This takes less than a minute."))
        logo_path = Path("/usr/share/simpleos/logo.png")
        if logo_path.exists():
            pixbuf = GdkPixbuf.Pixbuf.new_from_file_at_size(str(logo_path), 72, 72)
            box.pack_start(Gtk.Image.new_from_pixbuf(pixbuf), False, False, 0)
            box.reorder_child(box.get_children()[-1], 0)
        card = self.card()
        grid = Gtk.Grid(column_spacing=24, row_spacing=8)
        for row, (key, value) in enumerate(system_info()):
            k = Gtk.Label(label=key, xalign=0)
            k.get_style_context().add_class("key")
            v = Gtk.Label(label=value, xalign=0, ellipsize=3)  # 3 = Pango END
            grid.attach(k, 0, row, 1, 1)
            grid.attach(v, 1, row, 1, 1)
        card.pack_start(grid, False, False, 0)
        box.pack_start(card, False, False, 0)
        return box

    def page_network(self):
        box = self.page_box(_("Connect to the internet"),
                            _("The next steps download your browser and apps, so Simple OS needs the internet once."))
        card = self.card()
        self.net_status = Gtk.Label(label=_("Checking your connection ..."), xalign=0, wrap=True, max_width_chars=WRAP_CHARS)
        self.net_status.get_style_context().add_class("option-name")
        card.pack_start(self.net_status, False, False, 0)
        self.net_hint = self.dim("")
        card.pack_start(self.net_hint, False, False, 0)

        # Wi-Fi list (only visible with a Wi-Fi adapter)
        # A single click selects (the password field appears), double click/Enter connects
        self.net_list = Gtk.ListBox(selection_mode=Gtk.SelectionMode.SINGLE, activate_on_single_click=False)
        self.net_list.connect("row-selected", self.on_network_selected)
        self.net_list.connect("row-activated", lambda *_: self.on_network_connect(None))
        self.net_scroll = Gtk.ScrolledWindow(min_content_height=150, hscrollbar_policy=Gtk.PolicyType.NEVER)
        self.net_scroll.add(self.net_list)
        card.pack_start(self.net_scroll, True, True, 0)

        self.net_password_label = Gtk.Label(xalign=0)
        card.pack_start(self.net_password_label, False, False, 0)
        row = Gtk.Box(spacing=8)
        self.net_password = Gtk.Entry(visibility=False, placeholder_text=_("Wi-Fi password"), hexpand=True)
        self.net_password.set_icon_from_icon_name(Gtk.EntryIconPosition.SECONDARY, "view-reveal-symbolic")
        self.net_password.set_icon_tooltip_text(Gtk.EntryIconPosition.SECONDARY, _("Show the password"))
        self.net_password.connect("icon-press", lambda e, *_: e.set_visibility(not e.get_visibility()))
        self.net_password.connect("activate", self.on_network_connect)
        row.pack_start(self.net_password, True, True, 0)
        self.net_connect_btn = Gtk.Button(label=_("Connect"))
        self.net_connect_btn.connect("clicked", self.on_network_connect)
        row.pack_start(self.net_connect_btn, False, False, 0)
        self.net_action_btn = Gtk.Button(label=_("Search again"))  # also: "Turn on Wi-Fi", "Check again", ...
        self.net_action_btn.connect("clicked", self.on_network_action)
        row.pack_end(self.net_action_btn, False, False, 0)
        card.pack_start(row, False, False, 0)
        self.net_card = card
        box.pack_start(card, True, True, 0)
        self.net_later = self.dim(_("Not now? Just click Next. Later, click the network display in the taskbar "
                                  "(bottom right) to connect."))
        box.pack_start(self.net_later, False, False, 0)
        self.net_state = {}
        self.net_busy = False
        self.net_message = ""
        self.net_other = False  # "Use a different network" was clicked
        self.net_then_next = False  # Next was clicked with a typed password: connect first, then continue
        self.net_attempt = self.net_failed = None   # (network, password) tried last / that failed (#250)
        return box

    # --- Internet page: background threads for nmcli, GUI updates via GLib.idle_add
    def refresh_network(self, rescan="auto"):
        if self.net_busy:
            return
        self.net_busy = True
        self.net_status.set_text(_("Checking your connection ..."))
        self.net_action_btn.set_sensitive(False)
        self.net_connect_btn.set_sensitive(False)

        def work():
            state = network_state()
            nets = wifi_networks(state["wifi"], rescan) if state["wifi"] and state["radio"] else []
            GLib.idle_add(self.show_network, state, nets)
        threading.Thread(target=work, daemon=True).start()

    def show_network(self, state, nets):
        self.net_busy = False
        self.net_state = state
        view = network_view(state, nets, self.net_other)
        self.net_status.set_text(view["status"])
        ctx = self.net_status.get_style_context()
        (ctx.add_class if view["online"] else ctx.remove_class)("online")
        (ctx.remove_class if view["online"] else ctx.add_class)("offline")
        self.net_hint.set_text(self.net_message or view["hint"])  # success/error after Connect takes precedence
        self.net_message = ""
        self.net_action_btn.set_label(view["action"] or "")
        self.net_action_btn.set_visible(bool(view["action"]))
        for child in self.net_list.get_children():
            self.net_list.remove(child)
        for ssid, info, secured, in_use in view["rows"]:
            line = Gtk.Box(spacing=12)
            if in_use:
                line.pack_start(Gtk.Label(label="✔"), False, False, 0)
            name = Gtk.Label(label=ssid, xalign=0, ellipsize=3)
            name.get_style_context().add_class("option-name")
            line.pack_start(name, True, True, 0)
            line.pack_end(self.dim(info), False, False, 0)
            row = Gtk.ListBoxRow()
            row.add(line)
            row.network = (ssid, secured, in_use)
            self.net_list.add(row)
        for widget in (self.net_scroll, self.net_connect_btn):
            widget.set_visible(view["show_list"])
        self.net_card.set_valign(Gtk.Align.FILL if view["show_list"] else Gtk.Align.START)
        self.net_later.set_visible(not view["online"])
        self.net_list.show_all()
        self.net_password.set_visible(False)  # only when a network with a password is selected
        self.net_password_label.set_visible(False)
        self.net_connect_btn.set_sensitive(False)
        self.net_action_btn.set_sensitive(True)
        if view["online"] and not view["show_list"] and self.page == NETWORK_PAGE:
            self.next_btn.grab_focus()  # Enter continues
        return False

    def on_network_selected(self, _box, row):
        ssid, secured, in_use = getattr(row, "network", ("", False, False)) if row else ("", False, False)
        ask = bool(row) and secured and not in_use
        self.net_password.set_visible(ask)
        self.net_password.set_visibility(False)
        self.net_password.set_text("")
        self.net_password_label.set_text(_('Password for “{ssid}”:').format(ssid=ssid) if ask else "")
        self.net_password_label.set_visible(ask)
        self.net_connect_btn.set_sensitive(bool(row) and not in_use and not self.net_busy)
        if ask:
            self.net_password.grab_focus()

    def on_network_connect(self, _widget):
        row = self.net_list.get_selected_row()
        if not row or self.net_busy or not self.net_state.get("wifi"):
            return
        ssid, secured, in_use = row.network
        if in_use:
            return
        dev = self.net_state["wifi"]
        password = self.net_password.get_text() if secured else ""
        if secured and not password and ssid not in saved_networks():
            self.net_hint.set_text(_('Please type the password for "{ssid}", then click Connect.').format(ssid=ssid))
            self.net_password.grab_focus()
            return
        work = lambda: connect_wifi(dev, ssid, password, secured)  # noqa: E731
        self.net_attempt = (ssid, password)
        self.net_status.set_text(_('Connecting to {ssid} ...').format(ssid=ssid))
        self.net_busy = True
        self.net_connect_btn.set_sensitive(False)
        self.net_action_btn.set_sensitive(False)

        def run_work():
            try:
                ok, message = work()
            except Exception as err:  # never leave the page on "Connecting ..." with its buttons greyed out
                print(f"simpleos-welcome-wizard: connect {ssid}: {err!r}", file=sys.stderr)
                ok, message = False, _("That didn't work. Move closer to your router and try again.")
            GLib.idle_add(self.network_connected, ok, message)
        threading.Thread(target=run_work, daemon=True).start()

    def network_connected(self, ok, message):
        self.net_busy = False
        then_next, self.net_then_next = self.net_then_next, False
        if ok:
            self.net_message = message + _(" Click Next to continue.")  # show_network shows it after reloading
            self.net_other = False
            if then_next and self.page == NETWORK_PAGE:
                self.go_to(NETWORK_PAGE + 1)
                return False
            self.refresh_network(rescan="no")
        else:
            self.net_failed = self.net_attempt   # Next with this same password goes on (#250)
            self.net_status.set_text(message)
            self.net_connect_btn.set_sensitive(True)
            self.net_action_btn.set_sensitive(True)
            self.net_password.grab_focus()
        return False

    def on_network_action(self, _btn):
        if self.net_state.get("kind") and not self.net_other:  # "Use a different network"
            self.net_other = True
            self.refresh_network(rescan="yes")
            return
        if self.net_state.get("wifi") and not self.net_state.get("radio"):
            if not DRYRUN:
                nmcli("radio", "wifi", "on")
            GLib.timeout_add_seconds(3, lambda: self.refresh_network(rescan="yes") and False)
            self.net_status.set_text(_("Turning on Wi-Fi ..."))
            return
        self.refresh_network(rescan="yes")

    def page_browser(self):
        box = self.page_box(_("Choose your web browser"),
                            _("Links and Super+B open this browser. Missing browsers are installed for you."))
        self.firefox_note = self.dim("")  # before the radios: their "toggled" updates the hint
        box.pack_start(self.option_card(browser_options(self.browser), self.browser, self.on_browser, install_status), False, False, 0)
        box.pack_start(self.firefox_note, False, False, 0)
        box.pack_start(self.dim(_("You can change this later in Control Center → Apps.")), False, False, 0)
        return box

    def page_appearance(self):
        box = self.page_box(_("Make it yours"),
                            _("Pick a style for your apps and an accent color for menus, panel and windows."))
        card = self.card()
        mode_label = Gtk.Label(label=_("Apps"), xalign=0)
        mode_label.get_style_context().add_class("option-name")
        card.pack_start(mode_label, False, False, 0)
        modes = Gtk.Box(spacing=24)
        dark = Gtk.RadioButton.new_with_label(None, _("Dark"))
        light = Gtk.RadioButton.new_with_label_from_widget(dark, _("Light"))
        (light if self.mode == "light" else dark).set_active(True)
        dark.connect("toggled", self.on_mode, "dark")
        light.connect("toggled", self.on_mode, "light")
        modes.pack_start(dark, False, False, 0)
        modes.pack_start(light, False, False, 0)
        card.pack_start(modes, False, False, 0)
        card.pack_start(self.dim(_("The panel, menus and terminal always stay dark.")), False, False, 0)

        accent_label = Gtk.Label(label=_("Accent color"), xalign=0, margin_top=8)
        accent_label.get_style_context().add_class("option-name")
        card.pack_start(accent_label, False, False, 0)
        swatches = Gtk.Box(spacing=12)
        group = None
        provider = Gtk.CssProvider()
        provider.load_from_data("".join(
            f".simpleos .swatch-{n} {{ background-color: {h}; }}" for n, h in ACCENTS).encode())
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_USER + 3)
        for name, _hex in ACCENTS:
            swatch = Gtk.RadioButton.new_from_widget(group)
            group = group or swatch
            swatch.set_mode(False)  # draw as a button, without the radio circle
            swatch.set_tooltip_text(palette.name(name))
            ctx = swatch.get_style_context()
            ctx.add_class("swatch")
            ctx.add_class(f"swatch-{name}")
            swatch.set_active(name == self.accent)
            swatch.connect("toggled", self.on_accent, name)
            swatches.pack_start(swatch, False, False, 0)
        card.pack_start(swatches, False, False, 0)
        box.pack_start(card, False, False, 0)
        return box

    def option_row(self, name, status, desc):
        """The text of an option: "Name · status" in bold, the description under it (browsers, office suites,
        optional components)"""
        text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        n = Gtk.Label(label=f"{name}   ·   {status}" if status else name, xalign=0)
        n.get_style_context().add_class("option-name")
        text.pack_start(n, False, False, 0)
        text.pack_start(self.dim(desc), False, False, 0)
        return text

    def option_card(self, options, current, callback, status=None):
        """Card with radio options (key, name, description, ...); callback(key) when one is chosen."""
        card = self.card()
        group = None
        for key, name, desc, *_rest in options:
            radio = Gtk.RadioButton.new_from_widget(group)
            group = group or radio
            radio.add(self.option_row(name, status(key) if status else "", desc))
            radio.set_active(key == current)
            radio.connect("toggled", lambda r, k: r.get_active() and callback(k), key)
            card.pack_start(radio, False, False, 2)
        return card

    def page_office(self):
        box = self.page_box(_("Office suite"),
                            _("Documents, spreadsheets and presentations. Pick one or keep the system minimal."))

        def status(key):
            desktop_id = dict((k, d) for k, _n, _s, d in OFFICE)[key]
            return install_status(desktop_id) if desktop_id else ""
        box.pack_start(self.option_card(OFFICE, self.office, lambda k: setattr(self, "office", k), status),
                       False, False, 0)
        box.pack_start(self.dim(_("Already installed office apps are not removed.")), False, False, 0)
        return box

    def page_components(self):
        box = self.page_box(_("Optional components"),
                            _("Add extras now or later in the Software Center. Nothing is installed unless you turn it on."))
        card = self.card()
        self.component_switches = {}
        have = components.state()   # one Flatpak list for all of them
        for key, name, desc, size, _arg in COMPONENTS:
            row = Gtk.Box(spacing=16)
            done = have[key]
            row.pack_start(self.option_row(name, _("installed") if done else size, desc), True, True, 0)
            switch = Gtk.Switch(valign=Gtk.Align.CENTER, active=done, sensitive=not done)
            switch.connect("notify::active", self.on_component, key)
            row.pack_end(switch, False, False, 0)
            self.component_switches[key] = switch
            card.pack_start(row, False, False, 4)
        box.pack_start(card, False, False, 0)
        self.components_note = self.dim("")
        self.components_note.set_max_width_chars(WRAP_CHARS)   # wrap inside the fixed 760 px window instead of widening it
        box.pack_start(self.components_note, False, False, 0)
        links = Gtk.Box(spacing=12)
        help_link = Gtk.LinkButton(uri="https://usebottles.com", label=_("What runs with SOS Bridge?"),
                                   halign=Gtk.Align.START)
        help_link.connect("activate-link", lambda *_: run(["simpleos-windows-app", "--help-page"], wait=False) or True)
        links.pack_start(help_link, False, False, 0)
        box.pack_start(links, False, False, 0)
        box.pack_start(self.dim(_("Gaming Support: by turning it on you accept the Steam license agreement "
                                "(store.steampowered.com/subscriber_agreement).")), False, False, 0)
        self.update_components_note()
        return box

    def on_component(self, switch, _param, key):
        if switch.get_sensitive():         # an installed component's switch is only shown, not chosen
            self.components[key] = switch.get_active()
        self.update_components_note()

    def update_components_note(self):
        if not self.online:
            text = (_("You're offline – connect to the internet (step 2) to add these now, "
                    "or add them later in the Software Center."))
        else:
            chosen = [name for key, name, *_ in COMPONENTS if self.components.get(key)]
            if not chosen:
                text = _("Nothing selected – you can add these later in the Software Center.")
            else:
                text = _('Selected: {components} – additional downloads, installed at the end of the '
                         'setup.').format(components=', '.join(chosen))
        self.components_note.set_text(text)

    def components_checked(self, state):
        """Online? Without internet the switches wait for later (a download would only fail)."""
        self.online = bool(state.get("kind")) or DRYRUN
        have = components.state()
        for key, switch in self.component_switches.items():
            if not have[key]:
                switch.set_sensitive(self.online)
                if not self.online:
                    switch.set_active(False)
                    self.components[key] = False
        self.update_components_note()
        return False

    def page_progress(self):
        box = self.page_box(_("Installing your software"),
                            _("You will be asked for your password once. Please keep this window open."))
        card = self.card()
        row = Gtk.Box(spacing=12)
        self.spinner = Gtk.Spinner()
        row.pack_start(self.spinner, False, False, 0)
        self.status_label = Gtk.Label(label=_("Starting ..."), xalign=0, wrap=True, max_width_chars=WRAP_CHARS)
        self.status_label.get_style_context().add_class("option-name")
        row.pack_start(self.status_label, True, True, 0)
        card.pack_start(row, False, False, 0)
        # real progress (PROGRESS lines from simpleos-system-setup: apt and Flatpak), otherwise only the spinner
        self.stage_label = Gtk.Label(label="", xalign=0, wrap=True, max_width_chars=WRAP_CHARS)
        self.stage_label.get_style_context().add_class("dim-label")
        card.pack_start(self.stage_label, False, False, 0)
        self.bar = Gtk.ProgressBar(show_text=True, no_show_all=True)
        card.pack_start(self.bar, False, False, 0)
        self.helper_state = State()   # the helper's STEP/STAGE/PROGRESS lines (#202: read like the progress window)
        self.helper_log = []
        self.log_view = Gtk.TextView(editable=False, cursor_visible=False, monospace=True,
                                     wrap_mode=Gtk.WrapMode.CHAR)
        scroll = Gtk.ScrolledWindow(min_content_height=180)
        scroll.add(self.log_view)
        expander = Gtk.Expander(label=_("Details"))
        expander.add(scroll)
        card.pack_start(expander, True, True, 0)
        box.pack_start(card, True, True, 0)
        return box

    def page_apps(self):
        # #155: one name for the place to get apps – the Software Center (it opens Bazaar/GNOME Software for more)
        box = self.page_box(_("Get more apps"),
                            _("The Software Center installs popular apps like Steam, Spotify or Zoom with one click."))
        card = self.card()
        row = Gtk.Box(spacing=16)
        text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        n = Gtk.Label(label=_("Open the Software Center after setup"), xalign=0)
        n.get_style_context().add_class("option-name")
        text.pack_start(n, False, False, 0)
        text.pack_start(self.dim(_("Its button \"More apps\" leads to thousands more from Flathub.")), False, False, 0)
        row.pack_start(text, True, True, 0)
        switch = Gtk.Switch(valign=Gtk.Align.CENTER)
        switch.connect("notify::active", lambda sw, _p: setattr(self, "open_store", sw.get_active()))
        row.pack_end(switch, False, False, 0)
        card.pack_start(row, False, False, 0)
        box.pack_start(card, False, False, 0)
        box.pack_start(self.dim(_("You find the Software Center in the menu any time.\n"
                                "Run this wizard again any time from Menu → Help → Setup Wizard.")), False, False, 0)
        return box

    # --------------------------------------------------------- Navigation
    def go_to(self, index):
        self.page = max(0, min(index, len(STEPS) - 1))
        self.stack.set_visible_child(self.stack.get_children()[self.page])
        self.status_label.set_text(_("Starting ..."))
        for i, label in enumerate(self.step_labels):
            ctx = label.get_style_context()
            (ctx.add_class if i == self.page else ctx.remove_class)("active")
        self.back_btn.set_sensitive(self.page > 0)
        self.next_btn.set_label(_("Finish") if self.page == len(STEPS) - 1 else _("Next"))
        if self.page == NETWORK_PAGE:
            self.refresh_network()
        if self.page == EXTRAS_PAGE:
            threading.Thread(target=lambda: GLib.idle_add(self.components_checked, network_state()),
                             daemon=True).start()

    def on_next(self, _btn):
        row = self.net_list.get_selected_row() if self.page == NETWORK_PAGE else None
        typed = (row.network[0], self.net_password.get_text()) if row else None
        if (self.page == NETWORK_PAGE and self.net_password.get_visible() and self.net_password.get_text()
                and not self.net_busy and typed != self.net_failed):
            # typed the password but clicked Next instead of Connect: connect first, then continue. Not again with a
            # password that just failed (#250): the page says "Not now? Just click Next" – then Next goes on.
            self.net_then_next = True
            self.on_network_connect(None)
            if not self.net_busy:          # nothing started (no network selected, Wi-Fi off …): no later jump
                self.net_then_next = False
            return
        if self.page < len(STEPS) - 1:
            self.go_to(self.page + (2 if self.skip_network and self.page + 1 == NETWORK_PAGE else 1))
        else:
            self.finish()

    def on_back(self, _btn):
        if self.stack.get_visible_child() is self.progress_page:
            self.go_to(self.page)  # back to the last page
        else:
            self.go_to(self.page - (2 if self.skip_network and self.page - 1 == NETWORK_PAGE else 1))

    def on_browser(self, desktop_id):
        self.browser = desktop_id
        self.update_firefox_note()

    def removes_firefox(self):
        return removes_firefox(self.browser, self.initial_browser)

    def update_firefox_note(self):
        self.firefox_note.set_text(_("Firefox ESR will be removed completely to free up space.")
                                   if self.removes_firefox() else "")

    def on_mode(self, radio, mode):
        if radio.get_active() and self.mode != mode:
            self.mode = mode
            self.apply_css()

    def on_accent(self, swatch, name):
        if swatch.get_active():
            self.accent = name
            self.apply_css()

    # ---------------------------------------------------------- Finish
    @staticmethod
    def mark_done():
        if DRYRUN:
            print(f"DRYRUN: touch {FLAG}", flush=True)
            return
        CONFIG_DIR.mkdir(parents=True, exist_ok=True)
        FLAG.touch()

    def on_skip(self, _btn):
        self.mark_done()
        Gtk.main_quit()

    def system_changes(self):
        """Arguments for simpleos-system-setup; empty = nothing needs root."""
        return system_changes(self.browser, self.initial_browser, self.office, self.components)

    def confirm_firefox_removal(self):
        """Ask once before Firefox is removed (#250) – the dim line on the Browser page was the only hint. No keeps it."""
        if DRYRUN:
            return True
        d = Gtk.MessageDialog(transient_for=self, modal=True, message_type=Gtk.MessageType.QUESTION,
                              buttons=Gtk.ButtonsType.YES_NO, text=_("Remove Firefox ESR?"))
        # asked before anything is installed; the helper removes it only when the new browser is really there
        d.format_secondary_text(_("Once your new browser is installed, Firefox ESR can be removed to free up space. "
                                  "Your bookmarks in Firefox are kept in your home folder."))
        ok = d.run() == Gtk.ResponseType.YES
        d.destroy()
        return ok

    def finish(self):
        run(["simpleos-theme", "--mode", self.mode, "--accent", self.accent])
        if self.removes_firefox() and not self.confirm_firefox_removal():
            self.initial_browser = self.browser    # keep Firefox: system_changes() leaves --purge-firefox out
        args = self.system_changes()
        if not args:
            self.apply_user_settings()
            return
        # Progress page; a single pkexec call -> one graphical password dialog
        self.busy = True
        for btn in (self.back_btn, self.next_btn, self.skip_btn):
            btn.set_sensitive(False)
        self.stack.set_visible_child(self.progress_page)
        self.spinner.start()
        self.log_view.get_buffer().set_text("")
        self.helper_log = []
        self.helper_state = State()
        self.stage_label.set_text("")
        self.bar.hide()
        self.status_label.set_text(_("Waiting for your password ..."))
        threading.Thread(target=self.run_helper, args=(["pkexec", HELPER, *args],), daemon=True).start()

    def run_helper(self, cmd):
        """Runs in the background thread; GUI updates only via GLib.idle_add."""
        GLib.idle_add(self.append_log, "$ " + " ".join(cmd))
        if DRYRUN:
            print("DRYRUN:", " ".join(cmd), flush=True)
            GLib.idle_add(self.helper_done, 0)
            return
        # through a file, not a pipe (#250): the helper finishes its install even if this window ends
        try:
            rc = follow(cmd, lambda line: GLib.idle_add(self.append_log, line))
        except OSError as err:     # no file for the output (disk full, #269): an error, not "Waiting for …" forever
            GLib.idle_add(self.append_log, str(err))
            rc = 1
        GLib.idle_add(self.helper_done, rc)

    def append_log(self, line):
        self.helper_log.append(line)
        st = self.helper_state
        kind = st.feed(line) if line.startswith(("STEP: ", "STAGE: ", "PROGRESS: ")) else "text"
        if kind == "step":
            self.status_label.set_text(st.title)
            self.stage_label.set_text("")
            self.bar.hide()                       # new step: the bar only with its percentages
        elif kind == "stage":
            self.stage_label.set_text(st.message)
            return False                          # progress lines not into the detail log
        elif line.startswith("PROGRESS: "):
            if st.pct is not None:                # 0 % or unreadable: no bar yet
                pct = int(st.pct)
                self.bar.set_fraction(pct / 100)
                self.bar.set_text(f"{pct}%{time_left(pct, st.t0, st.remaining)}")
                self.bar.show()
            return False
        buf = self.log_view.get_buffer()
        buf.insert(buf.get_end_iter(), line + "\n")
        self.log_view.scroll_to_mark(buf.get_insert(), 0, False, 0, 0)
        return False

    def helper_done(self, code):
        self.busy = False
        self.spinner.stop()
        for btn in (self.back_btn, self.next_btn, self.skip_btn):
            btn.set_sensitive(True)
        if code in (126, 127):  # pkexec: password dialog cancelled or not authorized
            self.status_label.set_text(_("No password entered – nothing was installed or removed. "
                                       "Click Finish to try again or Back to change your choices."))
            self.next_btn.set_label(_("Finish"))
            return False
        self.bar.hide()
        self.stage_label.set_text("")
        if code == 3:   # only optional components failed (#126): everything else is set up
            # the helper names them in English ("Gaming Support"): the same texts as COMPONENTS, translated
            missing = [_(line[17:].strip()) for line in self.helper_log if line.startswith("OPTIONAL-FAILED: ")]
            names = ", ".join(dict.fromkeys(missing)) or _("an optional component")
            self.status_label.set_text(_('Everything is set up – except {names}: it could not be installed (no internet or not enough '
                                         'space?). You can add it later in the Software Center.').format(names=names))
            self.back_btn.set_sensitive(False)
            self.skip_btn.set_sensitive(False)
            self.next_btn.set_label(_("Close"))
            self.next_btn.disconnect_by_func(self.on_next)
            self.next_btn.connect("clicked", lambda _b: self.apply_user_settings())
            return False
        if code != 0:
            self.status_label.set_text(failure_text(self.helper_log))
            self.back_btn.set_sensitive(False)
            self.skip_btn.set_sensitive(False)
            self.next_btn.set_label(_("Close"))
            self.next_btn.disconnect_by_func(self.on_next)
            self.next_btn.connect("clicked", lambda _b: self.apply_user_settings(done=False))
            return False
        self.apply_user_settings()
        return False

    def apply_user_settings(self, done=True):
        self.hide()
        while Gtk.events_pending():
            Gtk.main_iteration()
        # Set the browser only once it is installed – otherwise browser-select would install it itself
        if (self.browser != current_browser() and is_installed(self.browser)) or DRYRUN:
            run(["simpleos-browser-select", "--set", self.browser])
        # Office entries in this account's menu for whatever is installed now (also when the suite was there already)
        run([OFFICE_MENU])
        # SOS Bridge just installed: its launcher as "SOS Bridge" in the menu right away (#156)
        if component_installed("bridge"):
            run(["/usr/local/bin/simpleos-windows-app", "--sync-menu"])
        run(["openbox", "--reconfigure"])  # reload the menu (e.g. without the Firefox entry, with the office entries)
        if done:
            self.mark_done()
        if self.open_store:
            run(["simpleos-software-center"], wait=False)
        Gtk.main_quit()


def selftest(win, dump):
    """SIMPLEOS_WIZARD_SELFTEST=1 (#202, #259): what a person does, without one – every page once, Next on the
    welcome page, Gaming Support on, Finish (the helper through pkexec, whatever pkexec is in PATH), then Close.
    The tools it would start are only written down. DUMP gets "PAGE<TAB>KIND<TAB>TEXT" per line, then
    "untouched<TAB>args<TAB>…" (the helper's arguments with nothing chosen), "next<TAB>page<TAB>N" (where Next on
    the welcome page went), "done<TAB>status<TAB>…" and "run<TAB>cmd<TAB>…".
    Exit 1 on a Python exception."""
    global run
    errors, lines = [], []

    def hook(etype, value, tb):
        errors.append(value)
        sys.__excepthook__(etype, value, tb)
    sys.excepthook = hook
    run = lambda cmd, wait=True: lines.append(("run", "cmd", " ".join(cmd)))   # noqa: E731

    def note(page, widget):
        lines.extend((page, kind, text.replace("\n", " ")) for kind, text, _cmd in widget_texts(widget))

    pages = win.stack.get_children()
    steps = iter(range(len(STEPS)))

    def show_pages():
        i = next(steps, None)
        if i is None:
            for label in win.step_labels:
                note("header", label)
            # what Finish would ask the helper for if nobody chose anything (#126: nothing optional is preselected)
            lines.append(("untouched", "args", " ".join(win.system_changes())))
            win.go_to(0)
            win.on_next(None)
            lines.append(("next", "page", str(win.page)))
            win.component_switches["gaming"].set_active(True)
            win.go_to(len(STEPS) - 1)
            win.on_next(None)               # Finish
            GLib.timeout_add(200, wait_helper)
            return False
        win.go_to(i)
        GLib.timeout_add(400, lambda: (note(STEPS[i], pages[i]), False)[1])
        return True

    def wait_helper():
        if win.busy:
            return True
        lines.append(("done", "status", win.status_label.get_text()))
        note("progress", win.progress_page)
        win.apply_user_settings(done=False)   # Close: the settings, then the window ends
        return False
    GLib.timeout_add(1500, lambda: (GLib.timeout_add(500, show_pages), False)[1])   # after the network check
    GLib.timeout_add(60000, Gtk.main_quit)
    Gtk.main()
    with open(dump, "w") as f:
        f.writelines(f"{a}\t{b}\t{c}\n" for a, b, c in lines)
    return 1 if errors else 0


def main():
    # Dark or light like the chosen mode (Wizard.apply_css) – before 1.2 it always stayed dark
    win = Wizard()
    if os.environ.get("SIMPLEOS_WIZARD_SELFTEST") == "1":
        return selftest(win, os.environ.get("SIMPLEOS_WIZARD_SELFTEST_DUMP", os.devnull))
    Gtk.main()
    return 0
