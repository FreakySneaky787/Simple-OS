"""The accent colors (#207): /usr/share/simpleos/palette, the one list simpleos-theme reads too.

ACCENTS = {key: (mocha, latte)} in the order the choosers show them. Without the file (Simple OS incomplete): blue only,
so the tools still start."""

PALETTE = "/usr/share/simpleos/palette"


def read(path=PALETTE):
    out = {}
    try:
        with open(path) as f:
            for line in f:
                fields = line.split()
                if len(fields) == 3 and not fields[0].startswith("#"):
                    out[fields[0]] = (fields[1], fields[2])
    except OSError:
        pass
    return out or {"blue": ("#89b4fa", "#1e66f5")}


ACCENTS = read()
