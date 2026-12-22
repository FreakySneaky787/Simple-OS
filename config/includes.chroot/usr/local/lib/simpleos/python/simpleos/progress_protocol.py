"""The progress protocol (#202): the lines the helpers and progress-filter write, read into a state – the progress
window (simpleos-progress), the Setup Wizard and the Software Center show the same thing from the same lines.

  TITLE:/STEP: <text>   a new step (its own percentages from 0)      STAGE:/MESSAGE: <text>   what the step does now
  PROGRESS:/PERCENT: <0–100> [<time left>]                           HINT: <text>   a note under the bar ("" = none)
  DONE: <text>   the last message                                    EXIT: <code>   the end
Other lines: zenity's "# text" and bare numbers, "47 % (7m 40s remaining)" of Timeshift, apt/dpkg noise (ignored).
No GTK."""
import gettext
import os
import re
import time

from simpleos.i18n import _


def _done_words():
    """The helpers' last STEP line: "Done" in English and in every language Simple OS ships – the root helpers write
    it in the system language (/etc/default/locale), which can differ from this session's (right after a language
    change, until the next sign-in)"""
    words = {"Done", _("Done")}
    base = "/usr/share/locale"
    try:
        langs = [lang for lang in os.listdir(base) if os.path.isfile(f"{base}/{lang}/LC_MESSAGES/simpleos.mo")]
    except OSError:
        langs = []
    for lang in langs:
        try:
            words.add(gettext.translation("simpleos", languages=[lang]).gettext("Done"))
        except OSError:
            pass
    return tuple(words)


DONE_WORDS = _done_words()


PCT = re.compile(r"(\d{1,3}(?:\.\d+)?)\s?%")
REMAIN = re.compile(r"\(([^()]*?) remaining\)")
BARS = re.compile(r"\[[#=\-.>*\s]*\]|\[\s*\d{1,3}%\s*\]")
MACHINE = re.compile(r"^[A-Z_]{2,}: ")
APT_NOISE = re.compile(r"^(\(Reading database|Reading database|Unpacking |Preparing to unpack|Setting up |Selecting "
                       r"previously unselected|Processing triggers for |(Get|Hit|Ign):\d|Fetched |Reading package lists|"
                       r"Building dependency tree|Reading state information)")


class State:
    def __init__(self, title=_("Working…"), message="", percent=None, fixed_title=False):
        self.title, self.message, self.pct, self.remaining = title, message, percent, ""
        self.fixed = fixed_title  # --title given: the helpers' STEP texts (raw point names) do not replace it
        self.exit, self.started = None, False
        self.done_text = ""  # the helper's "DONE: <text>" replaces --done
        self.hint = None     # "HINT: <text>" replaces --hint (None = --hint)
        self.t0 = time.monotonic()   # start of the current step: the time left is estimated from its speed

    def set_pct(self, val):
        try:
            v = max(0.0, min(100.0, float(val)))
        except ValueError:
            return False
        # 0 % is "nothing measurable yet" (Timeshift's first restore point sits there for many minutes, #119): show
        # it as working (gliding block) instead of a frozen 0 %
        self.pct = v if v > 0 else None
        return True

    def set_remaining(self, text):
        """Only a real time ("7m 40s", "0:12") and only with a percentage – never "???" or a time at 0 %."""
        text = text.strip()
        self.remaining = text if self.pct is not None and re.search(r"\d", text) else ""

    def feed(self, line):
        """Read one line; returns what it was: "step", "stage", "progress", "hint", "done", "exit", "text" (any
        other line that changed the message or the percentage) or None (empty, the helpers' FREE:/NEED: …, apt
        noise, an unreadable percentage)"""
        line = line.strip()
        if not line:
            return None
        if line.startswith("HINT:"):
            self.hint = line[5:].strip() or None
            return "hint"
        key, sep, val = line.partition(": ")
        val = val.strip()
        if sep and key in ("TITLE", "STEP"):
            self.started = True
            # the helpers translate "Done" (#43): on a German system the last step is "Fertig" – compare with both,
            # or the bar swung again and "Fertig" became the title at the very end. "Done – not installed: …"
            # is a last step too (it stays as the title, it says what is missing)
            done = val in DONE_WORDS
            if key == "STEP" and not val.startswith(DONE_WORDS):
                # new step (e.g. update: restore point -> apt -> Flatpak): its own progress from 0,
                # until then the bar swings – otherwise it would stand at 100 % and jump back
                self.pct, self.remaining, self.hint = None, "", None
                # and its old description ("Finishing up" of the restore point under "Installing updates", #129) –
                # empty until the step sends its own
                self.message = ""
                self.t0 = time.monotonic()
            if val and not done and (key == "TITLE" or not self.fixed):
                self.title = val
            return "step"
        elif sep and key in ("MESSAGE", "STAGE"):
            self.started, self.message = True, val
            return "stage"
        elif sep and key in ("PERCENT", "PROGRESS"):
            num, _, rest = val.partition(" ")
            if not self.set_pct(num):
                return None
            self.started = True
            self.set_remaining(rest)
            return "progress"
        elif sep and key == "DONE":
            self.done_text = val
            return "done"
        elif sep and key == "EXIT":
            try:
                self.exit = int(val)
            except ValueError:
                self.exit = 1
            return "exit"
        elif MACHINE.match(line) or APT_NOISE.match(line):
            return None  # FREE:/NEED:/PATH: … of the helpers, apt/dpkg's lines (#120)
        elif re.fullmatch(r"\d{1,3}(\.\d+)?", line):  # zenity: bare number
            self.started = self.set_pct(line) or self.started
            return "progress"
        elif line.startswith("#"):  # zenity: "# text"
            self.started, self.message = True, line.lstrip("# ").strip()
            return "text"
        else:
            self.started = True
            m = PCT.findall(line)
            if m:
                self.set_pct(m[-1])
            r = REMAIN.search(line)
            if r:
                self.set_remaining(r.group(1))
            text = BARS.sub(" ", REMAIN.sub(" ", line))
            text = PCT.sub(" ", text) if m else text
            text = re.sub(r"\b(complete|Progress:)\s*", " ", text) if m else text
            text = " ".join(text.split()).strip(" :·-")
            if text:
                self.message = text[:120]
        return "text"
