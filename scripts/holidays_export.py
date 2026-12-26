#!/usr/bin/env python3
"""Exports every country's public holidays from Python's `holidays` library (MIT) into the
table the app bundles (internal 895): `app/assets/holidays.txt.gz`, read by `planner`'s
`HolidayTable` (packages/planner/lib/src/holidays.dart). Run it again to move the years on or
take a newer release:

    python3.13 -m venv <scratch>/hvenv && <scratch>/hvenv/bin/pip install holidays
    <scratch>/hvenv/bin/python scripts/holidays_export.py app/assets/holidays.txt.gz

The table (UTF-8 text, gzip):

    holidays <library version> <first year>-<last year>
    C <code> <English name>|<language of its local names>     a country
    N <English name>|<local name>                             its names, numbered from 0
    Y <year> <days.name> ...                                  its holidays in a year: days since
                                                              the one before (1 January: 0), name
    S <subdivision code> <subdivision name>                   a region with other holidays:
    Y <year> <days.name> ...                                  the ones it adds (or names otherwise)
    R <year> <days> ...                                       the country's it doesn't keep

A local name equal to the English one is left out (`N Easter Monday`). Days with two holidays
have one name joined by "; ", as the library gives it.
"""

import datetime
import gzip
import re
import sys
import warnings

import holidays
from holidays import registry

FIRST, LAST = 2000, 2060
YEARS = range(FIRST, LAST + 1)


def load(code, subdiv=None, language=None):
    try:
        return holidays.country_holidays(code, subdiv=subdiv, years=YEARS, language=language)
    except Exception:
        return None


def clean(name):
    return (name or '').replace('|', '/').replace('\n', ' ').strip()


def year_lines(days, names_of):
    """`Y` lines for {date: name index}."""
    by_year = {}
    for d in sorted(days):
        by_year.setdefault(d.year, []).append(d)
    lines = []
    for year, ds in sorted(by_year.items()):
        prev, parts = datetime.date(year, 1, 1), []
        for d in ds:
            parts.append(f'{(d - prev).days}.{names_of(d)}')
            prev = d
        lines.append(f'Y {year} ' + ' '.join(parts))
    return lines


def country(code, cls):
    en = load(code, language='en_US') or load(code)
    if en is None:
        return []
    lang = en.default_language or ''
    local = load(code, language=lang) if lang and not lang.startswith('en') else None
    names, index = [], {}

    def name_index(english, there):
        key = (clean(english), clean(there) if there and clean(there) != clean(english) else '')
        if key not in index:
            index[key] = len(names)
            names.append(key)
        return index[key]

    body = year_lines(dict(en), lambda d: name_index(en[d], local.get(d) if local else None))
    regions = []
    aliases = en.get_subdivision_aliases() if hasattr(en, 'get_subdivision_aliases') else {}
    for sub in en.subdivisions:
        s = load(code, sub, 'en_US') or load(code, sub)
        if s is None:
            continue
        s_local = load(code, sub, lang) if local is not None else None
        added = {d: n for d, n in s.items() if en.get(d) != n}
        removed = [d for d in en if d not in s]
        if not added and not removed:
            continue
        regions.append(f'S {sub} {clean((aliases.get(sub) or [""])[0])}'.rstrip())
        regions += year_lines(added, lambda d: name_index(added[d], s_local.get(d) if s_local else None))
        by_year = {}
        for d in sorted(removed):
            by_year.setdefault(d.year, []).append(d)
        for year, ds in sorted(by_year.items()):
            prev, parts = datetime.date(year, 1, 1), []
            for d in ds:
                parts.append(str((d - prev).days))
                prev = d
            regions.append(f'R {year} ' + ' '.join(parts))
    title = re.sub(r'(?<=[a-z])(?=[A-Z])', ' ', cls)
    head = [f'C {code} {title}|{lang}']
    return head + [f'N {e}' + (f'|{l}' if l else '') for e, l in names] + body + regions


def main():
    warnings.filterwarnings('ignore')
    out = [f'holidays {holidays.__version__} {FIRST}-{LAST}']
    for _, (cls, code, *_) in sorted(registry.COUNTRIES.items(), key=lambda kv: kv[1][1]):
        out += country(code, cls)
    data = ('\n'.join(out) + '\n').encode('utf-8')
    with open(sys.argv[1], 'wb') as f:
        f.write(gzip.compress(data, 9, mtime=0))
    print(f'{sum(1 for l in out if l.startswith("C "))} countries, {len(data) // 1024} KB, '
          f'{len(gzip.compress(data, 9)) // 1024} KB compressed')


if __name__ == '__main__':
    main()
