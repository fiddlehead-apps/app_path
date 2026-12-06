#!/usr/bin/env python3
"""Checks that every UI text in SolaPathUI has a German translation.

    python3 scripts/check-strings.py

UI text is written in English in the code as L("...") calls; German lives in
SolaPathKit/Sources/SolaPathUI/Resources/de.lproj/Localizable.strings(dict).
Exit code 1 lists the missing keys.
"""
import os
import plistlib
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
UI = os.path.join(ROOT, "SolaPathKit", "Sources", "SolaPathUI")
DE = os.path.join(UI, "Resources", "de.lproj")

keys = set()
for dirpath, _, files in os.walk(UI):
    for f in files:
        if f.endswith(".swift"):
            text = open(os.path.join(dirpath, f), encoding="utf-8").read()
            keys.update(m.replace("\\\"", "\"") for m in re.findall(r'L\("((?:[^"\\]|\\.)*)"', text))

translated = set(re.findall(r'^"((?:[^"\\]|\\.)*)"\s*=', open(os.path.join(DE, "Localizable.strings"), encoding="utf-8").read(), re.M))
translated = {k.replace('\\"', '"') for k in translated}
with open(os.path.join(DE, "Localizable.stringsdict"), "rb") as f:
    translated |= set(plistlib.load(f).keys())

missing = sorted(keys - translated)
for k in missing:
    print("missing German:", k)
print(f"{len(keys)} keys, {len(missing)} missing")
sys.exit(1 if missing else 0)
