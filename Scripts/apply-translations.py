#!/usr/bin/env python3
"""Merge a language's translations from Localization/<lang>/*.json into the String Catalogs.

Each JSON file maps a catalog key (the English source text, or the named key such as
"streaming.home") to its translation:

    "Cancel": "Annuller"                                   # a plain string
    "%lld songs": {"one": "%lld sang", "other": "%lld sange"}   # plural variants
    "%lld of %lld episodes watched.": {"stringUnit": ..., "substitutions": ...}  # raw catalog entry

Every catalog listed below gets the translation for each key it holds. A key no catalog holds
yet (a string added since the catalogs were last synced in Xcode) is added to the tvOS catalog,
so Xcode keeps the translation when it extracts the key on the next build.

The script is idempotent: running it again rewrites the same entries. It only touches the
<lang> localization; English and the other languages are left as they are.

Usage: Scripts/apply-translations.py [--lang da] [--check]
  --check  report what would change and exit 1 if a catalog is out of date (writes nothing)
"""

import argparse
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

CATALOGS = [
    "Rivulet/Localizable.xcstrings",
    "Rivulet/InfoPlist.xcstrings",
    "TopShelfExtension/Localizable.xcstrings",
    "RivuletiOS/Localizable.xcstrings",
    "RivuletiOS/InfoPlist.xcstrings",
    "RivuletMac/Localizable.xcstrings",
]
# Where keys that no catalog holds yet are added.
NEW_KEY_CATALOG = "Rivulet/Localizable.xcstrings"


def load_translations(lang):
    folder = ROOT / "Localization" / lang
    files = sorted(folder.glob("*.json"))
    if not files:
        sys.exit(f"no translation files in {folder}")
    merged = {}
    for path in files:
        with path.open(encoding="utf-8") as handle:
            part = json.load(handle)
        for key, value in part.items():
            if key in merged and merged[key] != value:
                sys.exit(f"{path.name}: '{key}' is translated differently in another file")
            merged[key] = value
    return merged


def unit(value):
    return {"stringUnit": {"state": "translated", "value": value}}


def localization(value):
    """The catalog's localization object for one translation."""
    if isinstance(value, str):
        return unit(value)
    if isinstance(value, dict) and ("stringUnit" in value or "variations" in value or "substitutions" in value):
        return value
    if isinstance(value, dict) and "other" in value:
        return {"variations": {"plural": {form: unit(text) for form, text in value.items()}}}
    raise ValueError(f"unsupported translation value: {value!r}")


def with_language(localizations, lang, entry):
    updated = dict(localizations or {})
    updated[lang] = entry
    return {name: updated[name] for name in sorted(updated)}


def apply(lang, check):
    translations = load_translations(lang)
    used = set()
    catalogs = {}
    for relative in CATALOGS:
        path = ROOT / relative
        if path.exists():
            with path.open(encoding="utf-8") as handle:
                catalogs[relative] = json.load(handle)
    for data in catalogs.values():
        used.update(key for key in data.get("strings", {}) if key in translations)

    changed = []
    for relative, data in catalogs.items():
        strings = data.setdefault("strings", {})
        before = json.dumps(strings, sort_keys=True, ensure_ascii=False)
        for key, entry in strings.items():
            if entry.get("shouldTranslate") is False or key not in translations:
                continue
            entry["localizations"] = with_language(entry.get("localizations"), lang, localization(translations[key]))
        if relative == NEW_KEY_CATALOG:
            for key in sorted(set(translations) - used):
                strings[key] = {
                    "extractionState": "manual",
                    "localizations": {lang: localization(translations[key])},
                }
        if json.dumps(strings, sort_keys=True, ensure_ascii=False) != before:
            changed.append(relative)
            if not check:
                text = json.dumps(data, indent=2, separators=(",", " : "), ensure_ascii=False)
                (ROOT / relative).write_text(text + "\n", encoding="utf-8")

    missing = sorted(
        key
        for relative, data in catalogs.items()
        if relative in ("Rivulet/Localizable.xcstrings", "TopShelfExtension/Localizable.xcstrings", "Rivulet/InfoPlist.xcstrings")
        for key, entry in data.get("strings", {}).items()
        if entry.get("shouldTranslate") is not False and key not in translations
    )
    verb = "out of date" if check else "updated"
    for relative in changed:
        print(f"{verb}: {relative}")
    if missing:
        print(f"{len(missing)} tvOS keys have no '{lang}' translation yet:")
        for key in missing:
            print(f"  {key}")
    return 1 if (check and changed) else 0


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--lang", default="da")
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    sys.exit(apply(args.lang, args.check))


if __name__ == "__main__":
    main()
