"""Notifications of the Python tools (#198) – the same contract as sos_notify in lib/simpleos/common.sh.

Category x-simpleos: the dunst battery filter (simpleos-dunst) lets Simple OS's own notifications through.
Never an exception; without notify-send nothing happens. Texts are plain text: dunst renders the body as markup
(markup = full), so "&", "<", ">" are escaped here (#246) – the title needs nothing, dunst quotes it itself.
"""
import html
import shutil
import subprocess


def _base(app, icon, urgency="normal", expire_ms=None):
    cmd = ["notify-send", "-u", urgency, "-c", "x-simpleos", "-a", app, "-i", icon]
    return cmd + ["-t", str(expire_ms)] if expire_ms else cmd


def notify(title, text, app, icon, urgency="normal", expire_ms=None, wait=True):
    """Show title/text; wait=False does not wait for notify-send (a Rofi script must answer right away)."""
    if not shutil.which("notify-send"):
        return
    cmd = _base(app, icon, urgency, expire_ms) + [title, html.escape(text, quote=False)]
    try:
        if wait:
            subprocess.run(cmd, timeout=5, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        else:
            subprocess.Popen(cmd, start_new_session=True, stdin=subprocess.DEVNULL,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except (OSError, subprocess.SubprocessError):
        pass


def ask(title, text, button, app, icon, timeout=3600):
    """A notification with one button; True if the button or the notification itself was clicked (blocks until
    then or until it is closed – run it in a thread)."""
    if not shutil.which("notify-send"):
        return False
    cmd = _base(app, icon) + ["-A", "open=" + button, "-A", "default=" + button, title, html.escape(text, quote=False)]
    try:
        answer = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return False
    return answer in ("open", "default")
