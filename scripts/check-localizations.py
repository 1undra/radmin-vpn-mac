#!/usr/bin/env python3
"""Check that every localized key exists, with matching placeholders, in each language."""
from pathlib import Path
import json
import plistlib
import re
import subprocess

root = Path(__file__).resolve().parent.parent
cyrillic = re.compile('[\u0400-\u04ff]')
literal = re.compile(r'"((?:\\.|[^"\\\n])*)"')
placeholder = re.compile(r'%(?:\d+\$)?[\d.]*[@a-zA-Z]')
unescape = lambda text: text.replace('\\n', '\n')
used, errors = set(), []
for path in sorted((root / 'Sources/RadminMac').glob('*.swift')):
    for number, line in enumerate(path.read_text(encoding='utf-8').splitlines(), 1):
        for match in literal.finditer(line):
            if not cyrillic.search(match[1]):
                continue
            used.add(unescape(match[1]))
            if path.name != 'Localization.swift' and not line[:match.start()].endswith('L('):
                errors.append(f'{path.name}:{number}: text is not passed through L()')
# Status text sent by the engine is translated by the interface.
for match in re.finditer(r'phase\("\w+", "([^"]+)"\)', (root / 'native/src/main.rs').read_text(encoding='utf-8')):
    used.add(match[1])
folder = root / 'packaging/Localizations'
languages = sorted(path.stem for path in folder.glob('*.lproj'))
with (root / 'packaging/Info.plist').open('rb') as file:
    if sorted(plistlib.load(file)['CFBundleLocalizations']) != languages:
        errors.append('Info.plist: CFBundleLocalizations does not match packaging/Localizations')
for language in languages:
    path = folder / f'{language}.lproj/Localizable.strings'
    table = json.loads(subprocess.check_output(['/usr/bin/plutil', '-convert', 'json', '-o', '-', str(path)]))
    errors += [f'{language}: missing {key!r}' for key in sorted(used - table.keys())]
    errors += [f'{language}: unused {key!r}' for key in sorted(table.keys() - used)]
    errors += [f'{language}: placeholders differ in {key!r}' for key, value in table.items()
               if placeholder.findall(key) != placeholder.findall(value)]
    if language not in ('ru', 'uk'):
        errors += [f'{language}: untranslated {key!r}' for key, value in table.items() if cyrillic.search(value)]
if errors:
    raise SystemExit('\n'.join(errors))
print(f'Localizations complete: {len(used)} texts in {len(languages)} languages')
