#!/usr/bin/env python3
"""Insert the free-trial paywall strings into every Android locale from the canonical iOS catalog.

The full `sync_ios_content.py` regenerates all strings from the current iOS catalog, which has moved on
from the keys this Android source uses; until Android is ported to that content, new shared keys are
added one by one here. Idempotent: an existing key is replaced in place.

    python3 android/scripts/add_trial_strings.py
"""
from __future__ import annotations

import json
import re

from sync_ios_content import IOS, LOCALE_DIRS, RES, android_string, resource_name

KEYS = ("pro.startTrial", "pro.trial.badge", "pro.trial.then")


def main() -> None:
    strings = json.loads((IOS / "Localizable.xcstrings").read_text())["strings"]
    for locale, folder in LOCALE_DIRS.items():
        path = RES / folder / "strings.xml"
        text = path.read_text()
        for key in KEYS:
            unit = strings[key].get("localizations", {}).get(locale, {}).get("stringUnit")
            if not unit:
                raise SystemExit(f"Missing {locale}: {key}")
            name = resource_name(key)
            line = f'    <string name="{name}" formatted="false">{android_string(unit["value"])}</string>'
            pattern = re.compile(rf'^    <string name="{re.escape(name)}".*$', re.MULTILINE)
            if pattern.search(text):
                text = pattern.sub(lambda _: line, text)
            else:
                text = text.replace("</resources>", f"{line}\n</resources>")
        path.write_text(text)
    print(f"{len(KEYS)} keys x {len(LOCALE_DIRS)} locales")


if __name__ == "__main__":
    main()
