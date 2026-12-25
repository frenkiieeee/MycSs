#!/usr/bin/env python3
"""Checks that every text of the interface has its English (spec 028).

    scripts/check-strings.py            says what is wrong; exit code 1 if anything is
    scripts/check-strings.py --missing  prints the missing ones, ready to paste and translate

It fails when a text inside tr("...") or Text(rich: "...") is not in the English catalog,
when the values (%@) of the two do not match, when the catalog repeats a text or keeps one
that nobody uses, and when a text on screen does not go through tr().
"""
import glob
import re
import sys

sys.path.insert(0, __file__.rsplit("/", 1)[0])
from swift_strings import literals  # noqa: E402

CATALOG = "Resources/en.lproj/Localizable.strings"

# What a person sees that is the same in every language.
NAMES = {
    "MycSs", "Frenkiieeee", "@frenkiieeee", "GitHub", "AirDrop", "CPU", "RAM", "Spotify", "Apple Music", "CD", "Zoom",
    "SF Pro", "SF Pro Rounded", "New York", "SF Mono", "AirPods", "AirPods Max", "AirPods Pro", "AirPods Max (USB-C)",
    "Marta", "Español", "English", "Demo Song", "Another Song", "Demo", "Demo 2", "%@ %", "%@ s", "%@ h",
}
# Files that write to nobody: tests, and what is read from other programs or typed by the user.
ASIDE = ("/Harness/", "Lyrics/MusicGuess", "Lyrics/LyricsParser", "Lyrics/LyricsMatch", "Lyrics/LRCLib", "Render/DemoContent",
         "Notifications/SystemBannerCloser")
# Words typed by the user, in both languages (EventDraft).
TYPED = {"miércoles", "sábado"}

# The calls whose first text is on screen.
SHOWN = re.compile(r"(?:\b(?:Text|Button|Toggle|Section|Picker|LabeledContent|Label|TextField|DatePicker|DisclosureGroup"
                   r"|OptionCards|EmptyNote|help|accessibilityLabel|NSMenuItem)\((?:title: |text: )?"
                   r"|\b(?:title|body|text|message|label): |\bmessage = )$")
TRANSLATED = re.compile(r"(?:\btr\(|\brich:)\s*$")
SPANISH = re.compile(r"[áéíóúñÁÉÍÓÚÑ¿¡«»]")
LETTERS = re.compile(r"[A-Za-zÁÉÍÓÚÑáéíóúñ]{2}")


def unquote(text):
    return re.sub(r"\\(.)", lambda m: {"n": "\n", "t": "\t"}.get(m[1], m[1]), text)


def read_catalog():
    pairs = []
    for number, line in enumerate(open(CATALOG, encoding="utf-8"), 1):
        match = re.fullmatch(r'"((?:[^"\\]|\\.)*)" = "((?:[^"\\]|\\.)*)";\s*', line)
        if match:
            pairs.append((number, unquote(match[1]), unquote(match[2])))
    return pairs


def values(text):
    return len(re.findall(r"%(?:\d\$)?@", text))


def main():
    problems = []
    catalog = {}
    for number, key, english in read_catalog():
        if key in catalog:
            problems.append(f"{CATALOG}:{number}: repeated: {key!r}")
        catalog[key] = english
        if values(key) != values(english):
            problems.append(f"{CATALOG}:{number}: the values (%@) do not match: {key!r}")

    used, missing = set(), {}
    for path in sorted(glob.glob("Sources/MycSs/**/*.swift", recursive=True)):
        if any(part in path for part in ASIDE):
            continue
        source = open(path, encoding="utf-8").read()
        for text in literals(source):
            if TRANSLATED.search(text.before):
                after = re.match(r"\s*,\s*context:\s*\"([^\"]+)\"", source[text.end:])
                key = f"{text.text}#{after[1]}" if after else text.text
                used.add(key)
                if key not in catalog:
                    missing.setdefault(key, f"{path}:{text.line}")
                continue
            if text.text in NAMES or text.text in TYPED or not LETTERS.search(text.text.replace("%@", "")):
                continue
            if re.search(r"(?:Log\.\w+|print|context:|contains|hasPrefix|hasSuffix)\s*\(?\s*$", text.before):
                continue
            # A pattern that reads what is typed.
            if text.text.startswith("(?"):
                continue
            if SPANISH.search(text.text) or SHOWN.search(text.before):
                problems.append(f"{path}:{text.line}: not inside tr(): {text.text[:70]!r}")

    if "--missing" in sys.argv:
        for key in missing:
            quoted = key.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")
            print(f'"{quoted}" = "";')
        return 0
    problems += [f"{where}: without English: {key[:70]!r}" for key, where in missing.items()]
    problems += [f"{CATALOG}: nobody uses {key[:70]!r}" for key in catalog if key not in used]
    for problem in problems:
        print("   " + problem)
    if not problems:
        print(f"   {len(used)} texts, all of them in English")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
