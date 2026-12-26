"""Compares Note Duo's rendering with the CommonMark spec's examples (and GFM's extension
examples), section by section, with the spec's own HTML normalizer.

Usage (scripts/commonmark-check.sh runs it):
  python3 -E -s commonmark_report.py SPEC_DIR PROGRAM REPORT.md

SPEC_DIR holds spec.json (CommonMark), gfm_spec.txt (GFM) and normalize.py (the spec's).
PROGRAM is the compiled tool/spec_html.dart, run once with --batch.
"""
import collections
import json
import re
import subprocess
import sys

FENCE = '`' * 32


def gfm_extension_examples(path):
    """The GFM spec's examples marked with an extension (`example table`…)."""
    tests, section, state, ext = [], '', 0, ''
    md, html = [], []
    number = 0
    for line in open(path, encoding='utf-8', newline='\n'):
        stripped = line.strip()
        if state == 0 and stripped.startswith(FENCE + ' example'):
            state, ext, md, html = 1, stripped[len(FENCE + ' example'):].strip(), [], []
        elif state == 1 and stripped == '.':
            state = 2
        elif state == 2 and stripped == FENCE:
            number += 1
            if ext:
                tests.append({
                    'markdown': ''.join(md).replace('→', '\t'),
                    'html': ''.join(html).replace('→', '\t'),
                    'example': number,
                    'section': 'GFM: ' + section,
                })
            state = 0
        elif state == 1:
            md.append(line)
        elif state == 2:
            html.append(line)
        elif state == 0 and re.match('#+ ', line):
            section = re.sub('#+ ', '', line).strip()
    return tests


def load_tests(spec_dir):
    """CommonMark's examples, then GFM's extension examples."""
    return json.load(open(f'{spec_dir}/spec.json', encoding='utf-8')) + gfm_extension_examples(
        f'{spec_dir}/gfm_spec.txt')


def render(program, tests):
    """The program's results (`html`, `syntax`) for each test, in one run."""
    run = subprocess.run([program, '--batch'], input=json.dumps([t['markdown'] for t in tests]).encode(),
                         capture_output=True, check=True)
    return json.loads(run.stdout)


def main(spec_dir, program, report_path):
    sys.path.insert(0, spec_dir)
    from normalize import normalize_html  # the spec's, unmodified
    tests = load_tests(spec_dir)
    results = render(program, tests)

    rows = collections.OrderedDict()
    failures = []
    for t, r in zip(tests, results):
        ok = normalize_html(r['html']) == normalize_html(t['html'])
        row = rows.setdefault(t['section'], [0, 0, 0])
        row[1] += 1
        if ok:
            row[0] += 1
        else:
            if r['syntax']:
                row[2] += 1
            failures.append((t, r))

    total = sum(r[1] for r in rows.values())
    passed = sum(r[0] for r in rows.values())
    obsidian = sum(r[2] for r in rows.values())


    def table(section_filter):
        lines = ['| Section | Pass | Of | % | Failing on Obsidian syntax |', '|---|---:|---:|---:|---:|']
        p = n = o = 0
        for name, (ok, of, obs) in rows.items():
            if not section_filter(name):
                continue
            p, n, o = p + ok, n + of, o + obs
            lines.append(f'| {name} | {ok} | {of} | {100 * ok // of} | {obs or ""} |')
        lines.append(f'| **Total** | **{p}** | **{n}** | **{100 * p / n:.1f}** | {o} |')
        return '\n'.join(lines), p, n


    cm_table, cm_pass, cm_total = table(lambda s: not s.startswith('GFM: '))
    gfm_table, gfm_pass, gfm_total = table(lambda s: s.startswith('GFM: '))

    with open(report_path, 'w', encoding='utf-8') as out:
        out.write('# CommonMark and GFM spec results (generated)\n\n')
        out.write(f'CommonMark 0.31.2: **{cm_pass} of {cm_total}** examples pass.\n')
        out.write(f'GFM 0.29 extensions: **{gfm_pass} of {gfm_total}**.\n\n')
        out.write(cm_table + '\n\n' + gfm_table + '\n\n## Failures\n\n')
        for t, r in failures:
            out.write(f"### Example {t['example']} ({t['section']})"
                      f"{' — Obsidian syntax: ' + ', '.join(r['syntax']) if r['syntax'] else ''}\n\n")
            out.write('````markdown\n' + t['markdown'] + '````\n\nExpected:\n\n````html\n'
                      + normalize_html(t['html']) + '\n````\n\nNote Duo:\n\n````html\n'
                      + normalize_html(r['html']) + '\n````\n\n')

    print(cm_table)
    print()
    print(gfm_table)
    print(f'\nCommonMark {cm_pass}/{cm_total}, GFM extensions {gfm_pass}/{gfm_total}; '
          f'{obsidian} failures involve Obsidian-only syntax. Every failure: {report_path}')


if __name__ == '__main__':
    main(*sys.argv[1:4])
