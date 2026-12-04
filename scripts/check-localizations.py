#!/usr/bin/env python3
"""Validate catalog coverage and formatting, not linguistic translation quality.

Optionally compare catalogs with compiler-extracted strings from a DerivedData
folder: python3 scripts/check-localizations.py --stringsdata /path/to/DerivedData
"""
import argparse
from collections import Counter
import json
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
LANGUAGES = {"en", "pt-BR", "fr", "de", "hi", "it", "ja", "ko", "zh-Hans", "ru", "es"}
PLURALS = {
    **{language: {"one", "other"} for language in ("en", "de", "hi")},
    **{language: {"one", "many", "other"} for language in ("pt-BR", "fr", "it", "es")},
    **{language: {"other"} for language in ("ja", "ko", "zh-Hans")},
    "ru": {"one", "few", "many", "other"},
}
CATALOGS = {
    "wristonic Watch App": ROOT / "wristonic Watch App/Localizable.xcstrings",
    "WristonicWidgetsExtension": ROOT / "WristonicWidgets/Localizable.xcstrings",
}
FORMAT = re.compile(r"%(?:(\d+)\$)?(lld|ld|d|@|(?:\.\d+)?f)")


def placeholders(value):
    result = []
    for index, match in enumerate(FORMAT.finditer(value), 1):
        result.append((int(match[1] or index), match[2]))
    return Counter(result)


def units(node):
    if "stringUnit" in node:
        yield node["stringUnit"]
    for child in node.get("variations", {}).values():
        for variation in child.values():
            yield from units(variation)


def validate(extracted_root=None):
    errors = []
    catalogs = {}
    for target, path in CATALOGS.items():
        data = json.loads(path.read_text())
        catalogs[target] = data["strings"]
        if data["sourceLanguage"] != "en":
            errors.append(f"{path}: source language must remain en")
        for key, entry in data["strings"].items():
            label = f"{path.relative_to(ROOT)}: {key!r}"
            if entry.get("shouldTranslate") is False:
                if key.lower() != "wristonic":
                    errors.append(f"{label}: unexpected translation exclusion")
                continue
            localizations = entry.get("localizations", {})
            if set(localizations) != LANGUAGES:
                errors.append(f"{label}: languages differ: {set(localizations) ^ LANGUAGES}")
            for language, localization in localizations.items():
                plural = localization.get("variations", {}).get("plural")
                if plural is not None and set(plural) != PLURALS[language]:
                    errors.append(f"{label} [{language}]: incomplete plural categories")
                strings = list(units(localization))
                if not strings:
                    errors.append(f"{label} [{language}]: no strings")
                for unit in strings:
                    value = unit.get("value", "")
                    if not value.strip() or unit.get("state") != "translated":
                        errors.append(f"{label} [{language}]: empty or unfinished translation")
                    if placeholders(value) != placeholders(key):
                        errors.append(f"{label} [{language}]: placeholder mismatch in {value!r}")
    if extracted_root:
        found = set()
        for path in Path(extracted_root).rglob("*.stringsdata"):
            for target, catalog in catalogs.items():
                if f"/{target}.build/" not in str(path):
                    continue
                found.add(target)
                data = json.loads(path.read_text())
                for entry in data.get("tables", {}).get("Localizable", []):
                    if entry["key"] not in catalog:
                        errors.append(f"{target}: extracted string missing from catalog: {entry['key']!r}")
        for target in catalogs.keys() - found:
            errors.append(f"No compiler extraction found for {target}")
    return errors


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--stringsdata", type=Path)
    args = parser.parse_args()
    errors = validate(args.stringsdata)
    if errors:
        print("\n".join(errors), file=sys.stderr)
        sys.exit(1)
    print("Localization validation passed: app and widget, 11 languages, plural forms and placeholders.")
