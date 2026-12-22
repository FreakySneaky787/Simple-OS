"""The progress window simpleos-progress, fed through a file (#203: started, fed and ended by hand in four places of
the Python tools – Hardware & Drivers, Control Center → Language, SOS Bridge twice).

    with Feed(_("Installing drivers"), _("Drivers installed"), hint=…, app=…, icon=…) as feed:
        feed.write("STEP: …")
        rc = subprocess.call(cmd, stdout=feed.file, stderr=log)
        feed.exit(rc)

The window appears with the first line (so it does not cover a pkexec password dialog) and follows the file: STEP,
MESSAGE, PROGRESS … (see simpleos-progress). exit(rc) ends it: 0 -> the full bar stands briefly, otherwise it closes.
Leaving the block without exit() ends it as failed (an exception on the way). Then the block waits for the window
(wait seconds, None = until it is closed) and removes the file. Without the progress tool there is no window – the
file is fed all the same (feed.shown says which)."""
import os
import subprocess
import tempfile
import time

PROGRESS = "/usr/local/bin/simpleos-progress"


class Feed:
    def __init__(self, title, done, hint=None, app=None, icon=None, extra=(), prefix="simpleos-progress.", wait=None):
        self.args = ["--title", title, "--done", done, *(["--hint", hint] if hint else []),
                     *(["--app", app] if app else []), *(["--icon-name", icon] if icon else []), *extra]
        self.prefix, self.wait = prefix, wait
        self.window = self.file = self.path = None
        self.ended = False

    @property
    def shown(self):
        return self.window is not None

    def __enter__(self):
        fd, self.path = _temp(self.prefix)
        os.close(fd)
        # line-buffered: each line reaches the file at once, before a command started with stdout=feed.file writes
        self.file = open(self.path, "a", buffering=1)
        if os.access(PROGRESS, os.X_OK):
            self.window = subprocess.Popen([PROGRESS, "--follow", self.path, *self.args, "--pid", str(os.getpid())],
                                           stderr=subprocess.DEVNULL)
        return self

    def write(self, line):
        self.file.write(line.rstrip("\n") + "\n")

    def exit(self, rc):
        if not self.ended:
            self.write(f"EXIT: {rc}")
            self.ended = True

    def __exit__(self, *_exc):
        try:
            self.exit(1)
            self.file.close()
            if self.window:
                try:
                    self.window.wait(timeout=self.wait)
                except subprocess.TimeoutExpired:
                    pass
        finally:
            os.unlink(self.path)
        return False


def _temp(prefix):
    """tempfile.mkstemp in the session's runtime folder, which is in memory: with a full disk Python finds no temporary
    folder at all, and then not even an app could be removed to make room"""
    try:
        return tempfile.mkstemp(prefix=prefix, dir=os.environ["XDG_RUNTIME_DIR"])
    except (KeyError, OSError):
        return tempfile.mkstemp(prefix=prefix)


def run(cmd, title, done, hint=None, app=None, icon=None, stderr=None, **kw):
    """One command into the window (its stdout); its exit code. Hardware & Drivers and Control Center → Language."""
    with Feed(title, done, hint=hint, app=app, icon=icon, **kw) as feed:
        rc = subprocess.call(cmd, stdout=feed.file, stderr=stderr)
        feed.exit(rc)
    return rc


def follow(cmd, on_line, env=None, prefix="simpleos-helper.", poll=0.15):
    """Run cmd with its output (stdout + stderr) going to a file, call on_line(line) for each line as it comes, and
    return its exit code (127 if it cannot start). #250: a pipe tied the root helper to the window – if the reader
    ended (sign-out, a crash), the helper died of SIGPIPE at its next line, half-way through an install. A file never
    breaks, and the command runs in its own session, so it finishes even if the window does not. Append mode (#269):
    flathub-install opens the output again (tee -a /dev/fd/N) – without O_APPEND the helper went on writing at its own
    old position, over Flatpak's lines and behind the reader. OSError if the file cannot be made (disk full)."""
    fd, path = _temp(prefix)
    os.close(fd)
    try:
        with open(path, "a") as out:
            try:
                proc = subprocess.Popen(cmd, stdout=out, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, env=env,
                                        start_new_session=True)
            except OSError as err:
                on_line(str(err))
                return 127
        rest = ""
        with open(path, encoding="utf-8", errors="replace") as feed:
            while True:
                ended = proc.poll() is not None    # before reading: what it wrote before ending is read below
                chunk = feed.read()
                if chunk:
                    *lines, rest = (rest + chunk).split("\n")
                    for line in lines:
                        on_line(line)
                elif ended:
                    break
                else:
                    time.sleep(poll)
        if rest:
            on_line(rest)
        return proc.returncode
    finally:
        os.unlink(path)


def remaining(pct, t0):
    """' · about 4 min left' from the speed of this step so far (t0 = its start, time.monotonic()); only from 3 % –
    before that too inaccurate – and never at 100 %"""
    from simpleos.i18n import _
    if pct < 3 or pct >= 100:
        return ""
    left = (time.monotonic() - t0) * (100 - pct) / pct
    if left < 60:
        return _(" · less than a minute left")
    return _(' · about {minutes} min left').format(minutes=int(left / 60 + 0.5))


def time_left(pct, t0, rest=""):
    """The time-left text behind a percentage: the tool's own estimate (rest) if it sent one, else remaining()"""
    from simpleos.i18n import _
    if rest and pct < 100:
        return _(' · about {rest} left').format(rest=rest)
    return remaining(pct, t0)
