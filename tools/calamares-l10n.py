#!/usr/bin/env python3
"""Simple OS – corrected translations of the installer (Calamares 3.2, #193).

Calamares loads /usr/share/calamares/lang/calamares_<lang>.qm before the translation built into it
(src/libcalamares/utils/Retranslator.cpp, tryLoad: appDataDir/lang/ first, then :/lang/). That file replaces the whole
translation, so it is made from Calamares' own .ts of exactly the installed version plus the fixes below.

What the fixes are about (seen in a German installation, 2026-12-07):
  - the summary said "Setze Zeitzone auf EuropeBerlin" (the "/" missing in the German text),
  - the summary's partition line stayed English: PartitionViewStep calls QCoreApplication::translate() with a context
    in a variable, lupdate never extracted those texts – no language has them; added here for de and fr,
  - Swiss spelling (Grösse, regelmässig …) in the German translation,
  - French "Configurer timezone sur …" (half English).
Not fixable here: the "Toggle log" button (a fixed English text in ExecutionViewStep.cpp, not translatable).

Usage: ./tools/calamares-l10n.sh (runs this in a Debian 12 container with Calamares' source package and lrelease).
  calamares-l10n.py SRC_LANG_DIR OUT_DIR   -> OUT_DIR/calamares_<lang>.qm for every language in FIXES
"""
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

# context -> {source: translation}; a source that is not in the .ts yet is added
FIXES = {
    "de": {
        "Config": {
            "Set timezone to %1/%2.": "Zeitzone auf %1/%2 setzen.",
        },
        "PartitionViewStep": {
            "Install %1 <strong>alongside</strong> another operating system.":
                "%1 <strong>neben</strong> einem anderen Betriebssystem installieren.",
            "<strong>Erase</strong> disk and install %1.":
                "Festplatte <strong>löschen</strong> und %1 installieren.",
            "<strong>Replace</strong> a partition with %1.":
                "Eine Partition durch %1 <strong>ersetzen</strong>.",
            "<strong>Manual</strong> partitioning.":
                "<strong>Manuelle</strong> Partitionierung.",
            "Install %1 <strong>alongside</strong> another operating system on disk <strong>%2</strong> (%3).":
                "%1 <strong>neben</strong> einem anderen Betriebssystem auf Festplatte <strong>%2</strong> (%3) "
                "installieren.",
            "<strong>Erase</strong> disk <strong>%2</strong> (%3) and install %1.":
                "Festplatte <strong>%2</strong> (%3) <strong>löschen</strong> und %1 installieren.",
            "<strong>Replace</strong> a partition on disk <strong>%2</strong> (%3) with %1.":
                "Eine Partition auf Festplatte <strong>%2</strong> (%3) durch %1 <strong>ersetzen</strong>.",
            "<strong>Manual</strong> partitioning on disk <strong>%1</strong> (%2).":
                "<strong>Manuelle</strong> Partitionierung auf Festplatte <strong>%1</strong> (%2).",
            "Disk <strong>%1</strong> (%2)": "Festplatte <strong>%1</strong> (%2)",
        },
    },
    "fr": {
        "Config": {
            "Set timezone to %1/%2.": "Définir le fuseau horaire sur %1/%2.",
        },
        "PartitionViewStep": {
            "Install %1 <strong>alongside</strong> another operating system.":
                "Installer %1 <strong>à côté</strong> d’un autre système d’exploitation.",
            "<strong>Erase</strong> disk and install %1.":
                "<strong>Effacer</strong> le disque et installer %1.",
            "<strong>Replace</strong> a partition with %1.":
                "<strong>Remplacer</strong> une partition par %1.",
            "<strong>Manual</strong> partitioning.":
                "Partitionnement <strong>manuel</strong>.",
            "Install %1 <strong>alongside</strong> another operating system on disk <strong>%2</strong> (%3).":
                "Installer %1 <strong>à côté</strong> d’un autre système d’exploitation sur le disque "
                "<strong>%2</strong> (%3).",
            "<strong>Erase</strong> disk <strong>%2</strong> (%3) and install %1.":
                "<strong>Effacer</strong> le disque <strong>%2</strong> (%3) et installer %1.",
            "<strong>Replace</strong> a partition on disk <strong>%2</strong> (%3) with %1.":
                "<strong>Remplacer</strong> une partition du disque <strong>%2</strong> (%3) par %1.",
            "<strong>Manual</strong> partitioning on disk <strong>%1</strong> (%2).":
                "Partitionnement <strong>manuel</strong> du disque <strong>%1</strong> (%2).",
            "Disk <strong>%1</strong> (%2)": "Disque <strong>%1</strong> (%2)",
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
            if src in todo.get(cname, {}):
                for child in list(tr):
                    tr.remove(child)
                tr.text = todo[cname].pop(src)
                tr.attrib.pop("type", None)
            elif pattern is not None and tr.text and m.get("numerus") != "yes":
                tr.text = pattern.sub(lambda w: words[w.group(1)], tr.text)
    for cname, msgs in todo.items():   # texts lupdate never saw
        ctx = contexts.get(cname)
        if ctx is None:
            ctx = ET.SubElement(root, "context")
            ET.SubElement(ctx, "name").text = cname
        for src, text in msgs.items():
            m = ET.SubElement(ctx, "message")
            ET.SubElement(m, "source").text = src
            ET.SubElement(m, "translation").text = text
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
