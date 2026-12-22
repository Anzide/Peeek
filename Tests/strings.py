"""Checks that every string in the code is translated, with matching placeholders, in every language."""
import json
import pathlib
import re
import subprocess
import sys

root = pathlib.Path(__file__).resolve().parent.parent
used = set()
for source in (root / "Sources").glob("*.swift"):
    for key in re.findall(r'String\(localized: "((?:[^"\\]|\\.)*)"\)', source.read_text()):
        used.add(re.sub(r"\\\([^()]*\)", "%@", key))
used.add("%lld ms")  # A SwiftUI Text literal


def placeholders(text):
    return sorted(re.sub(r"\d+\$", "", item) for item in re.findall(r"%(?:\d+\$)?(?:@|lld)", text))


bad = 0
for path in sorted((root / "Support").glob("*.lproj/Localizable.strings")):
    table = json.loads(subprocess.check_output(["plutil", "-convert", "json", "-o", "-", path]))
    wrong = [k for k in used & table.keys() if placeholders(k) != placeholders(table[k])]
    problems = {"missing": used - table.keys(), "unused": table.keys() - used, "placeholders": wrong}
    bad += any(problems.values())
    print("FAIL" if any(problems.values()) else "PASS", path.parent.name, {k: v for k, v in problems.items() if v} or "")
sys.exit(bool(bad))
