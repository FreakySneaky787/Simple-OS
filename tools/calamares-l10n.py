#!/usr/bin/env python3
"""Simple OS – corrected translations of the installer (Calamares 3.3, #193).

Calamares loads /usr/share/calamares/lang/calamares_<lang>.qm before the translation built into it
(src/libcalamares/utils/Retranslator.cpp, tryLoad: appDataDir/lang/ first, then :/lang/). That file replaces the whole
translation, so it is made from Calamares' own .ts of exactly the installed version plus the fixes below.

What the fixes are about (3.3.14; 3.2 also had "EuropeBerlin" and an English partition line, both fixed there now):
  - Swiss spelling (Grösse, regelmässig …) in the German translation,
  - "Ersetze eine Partition …" as an instruction to the reader, where the page says what the installer will do,
  - "Erstelleneue ext4 Partition": a space missing in German (every summary has that line, /boot is a partition of its own),
  - "à côté" without a space after it in French,
  - "(plusieurs secondes)" instead of the number: the French texts have three plural forms, Qt takes the first two.
A fix whose text Calamares does not have any more stops this tool: look at the new text, then change or drop the fix.

Usage: ./tools/calamares-l10n.sh (runs this in a Debian 13 container with Calamares' source package and lrelease).
  calamares-l10n.py SRC_LANG_DIR OUT_DIR   -> OUT_DIR/calamares_<lang>.qm for every language in FIXES
"""
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

# context -> {source: translation}
FIXES = {
    "de": {
        "PartitionViewStep": {
            "<strong>Replace</strong> a partition with %1": "Eine Partition durch %1 <strong>ersetzen</strong>",
        },
        "FillGlobalStorageJob": {
            "Set up <strong>new</strong> %2 partition with mount point <strong>%1</strong>%3":
                "Erstelle <strong>neue</strong> %2 Partition mit Einhängepunkt <strong>%1</strong>%3",
        },
    },
    "fr": {
        "PartitionViewStep": {
            "Install %1 <strong>alongside</strong> another operating system":
                "Installer %1 <strong>à côté</strong> d’un autre système d’exploitation",
        },
    },
}
# words replaced in every translation of a language (whole words)
WORDS = {
    "de": {"Grösse": "Größe", "Grössen": "Größen", "grösser": "größer", "auszuschliessen": "auszuschließen",
           "regelmässig": "regelmäßig"},
    "fr": {},
}


def fix(ts_in, ts_out, lang):
    tree = ET.parse(ts_in)
    root = tree.getroot()
    todo = {ctx: dict(msgs) for ctx, msgs in FIXES[lang].items()}
    words = WORDS[lang]
    pattern = re.compile(r"\b(" + "|".join(map(re.escape, words)) + r")\b") if words else None
    contexts = {c.findtext("name"): c for c in root.findall("context")}
    for cname, ctx in contexts.items():
        for m in ctx.findall("message"):
            src = m.findtext("source") or ""
            tr = m.find("translation")
            if tr is None:
                continue
            forms = tr.findall("numerusform")
            if lang == "fr" and len(forms) == 3:   # one, many (millions), other – Qt knows one and other
                tr.remove(forms[1])
            if src in todo.get(cname, {}):
                for child in list(tr):
                    tr.remove(child)
                tr.text = todo[cname].pop(src)
                tr.attrib.pop("type", None)
            elif pattern is not None and tr.text and m.get("numerus") != "yes":
                tr.text = pattern.sub(lambda w: words[w.group(1)], tr.text)
    left = [f"{cname}: {src}" for cname, msgs in todo.items() for src in msgs]
    if left:
        sys.exit(f"calamares-l10n: {lang}: not in this Calamares any more: " + "; ".join(left))
    tree.write(ts_out, encoding="utf-8", xml_declaration=True)


def main(argv):
    src_dir, out_dir = Path(argv[1]), Path(argv[2])
    out_dir.mkdir(parents=True, exist_ok=True)
    for lang in FIXES:
        ts = out_dir / f"calamares_{lang}.ts"
        fix(src_dir / f"calamares_{lang}.ts", ts, lang)
        subprocess.run(["lrelease", "-silent", str(ts), "-qm", str(out_dir / f"calamares_{lang}.qm")], check=True)
        ts.unlink()
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
