// Records random terminal sessions with xterm.js, the engine of VS Code's and Obsidian's
// terminals: what is written, the resizes, and the screen after every step. test/xterm_js_test.dart
// replays them through the Dart emulator.
//
//   node tool/xterm_js_sessions.js <folder> test/fixtures/xterm_js_sessions.json.gz
//
// <folder> holds npm's `@xterm/headless` (6.1.0-beta.335 was used) as headless/ and
// `@xterm/addon-unicode11` as addon-unicode11/.
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');

const [, , folder, out, sessions = '24'] = process.argv;
const { Terminal } = require(path.resolve(folder, 'headless/lib-headless/xterm-headless.js'));
const { Unicode11Addon } = require(path.resolve(folder, 'addon-unicode11/lib/addon-unicode11.js'));

const CSI = '\x1b[';

/** A repeatable random number generator (mulberry32). */
function randomOf(seed) {
  return () => {
    seed |= 0;
    seed = (seed + 0x6d2b79f5) | 0;
    let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** A session of one kind: its first size, then writes and resizes. */
function sessionOf(kind, random) {
  const n = (k) => Math.floor(random() * k);
  const pick = (a) => a[n(a.length)];
  const times = (k, make) => Array.from({ length: k }, make);
  const place = () => `${1 + n(20)};${1 + n(60)}`;

  let line = 0;
  const words = ['alpha', 'beta', 'gamma', 'delta', 'one', 'two', '$ ls', 'path/to/file', '│ box │', '────', 'x'];
  const text = () => {
    const said = times(1 + n(14), () => pick(words) + ' ').join('');
    return `${line++}:${said}`;
  };

  const basic = [
    () => text() + '\r\n',
    () => text(),
    () => times(1 + n(12), () => text() + '\r\n').join(''),
    () => '\r',
  ];
  // As programs built on Ink (Claude Code) redraw: up line by line, then everything anew.
  const ink = [
    () => (CSI + '2K' + CSI + '1A').repeat(1 + n(6)) + CSI + '2K' + CSI + 'G',
    () => CSI + 'H' + CSI + '2J' + CSI + '3J',
    () => CSI + 'J',
    () => CSI + 'K',
  ];
  const cursor = [
    () => CSI + place() + 'H',
    () => CSI + (1 + n(8)) + pick(['A', 'B', 'C', 'D', 'E', 'F', 'G', 'd']),
    () => '\x1b7' + CSI + place() + 'Hmoved\x1b8',
    () => CSI + 's' + CSI + (1 + n(9)) + 'Aup' + CSI + 'u',
    () => CSI + (1 + n(20)) + 'H',
    () => CSI + ';' + (1 + n(60)) + 'H',
    () => CSI + n(4) + pick(['a', 'e', 'I', 'Z', '`']),
  ];
  const edit = [
    () => CSI + (1 + n(6)) + pick(['L', 'M', 'P', '@', 'X', 'S', 'T']),
    () => CSI + pick(['0', '1', '2']) + pick(['J', 'K']),
    () => {
      const top = 1 + n(8);
      return `${CSI}${top};${top + 1 + n(10)}r`;
    },
    () => CSI + 'r',
    () => '\x1bM',
    () => '\x1bD',
    () => '\t',
    () => '\b',
  ];
  const wide = [
    () => '漢字'.repeat(1 + n(20)),
    () => '👍 ok '.repeat(1 + n(9)),
    () => 'e\u0301a\u0308 '.repeat(1 + n(9)),
    () => '한국어 '.repeat(1 + n(6)) + '\r\n',
  ];
  const rgb = (between) => times(3, () => n(256)).join(between);
  const codes = [
    ...['0', '', '1', '2', '3', '4', '5', '7', '8', '9', '21', '22', '23', '24', '25', '27', '28', '29'],
    ...['4:3', '4:0', '31', '42', '39', '49', '95', '103'],
    '38;5;' + n(256),
    '48;5;' + n(256),
    '38;2;' + rgb(';'),
    '48:2::' + rgb(':'),
    '38:5:' + n(256),
    ...['58;5;12', '58:2::1:2:3', '38;2;300;1;1'],
  ];
  const styles = [
    () => CSI + times(1 + n(3), () => pick(codes)).join(';') + 'm',
    () => CSI + pick(codes) + 'm' + text(),
  ];
  const full = [() => CSI + '?1049h', () => CSI + '?1049l'];
  const odd = [
    ...['>4;2m', '>1u', '<u', '?u', '=0;1u', '2 q'].map((s) => CSI + s),
    ...['\x1bP+q544e\x1b\\', '\x1b_Gi=31,s=1;AAAA\x1b\\', '\x1b%G', '\x1b*B', '\x1b]133;A\x07'],
    ...['?2004h', '?1h', '3\r4m'].map((s) => CSI + s),
    '\x1bP$qm\x1b\\',
    ...['?2026h', '?2026l'].map((s) => CSI + s),
    '\x1b(0lqk\x1b(B',
  ].map((s) => () => s);

  const sets = {
    plain: [basic],
    ink: [basic, basic, ink],
    cursor: [basic, ink, cursor],
    edit: [basic, ink, cursor, edit],
    wide: [basic, wide, ink],
    alt: [basic, cursor, full, ink],
    sgr: [basic, styles, styles, ink],
    odd: [basic, odd, styles, ink],
  }[kind];

  const steps = [];
  const count = 12 + n(25);
  let columns = 20 + n(80);
  let rows = 5 + n(25);
  const start = [columns, rows];
  for (let i = 0; i < count; i++) {
    if (random() >= 0.3) {
      steps.push({ write: pick(pick(sets))() });
      continue;
    }
    const which = n(3);
    if (which !== 1) columns = Math.max(12, columns + n(41) - 20);
    if (which !== 0) rows = Math.max(3, rows + n(13) - 6);
    steps.push({ resize: [columns, rows] });
  }
  return { start, steps };
}

/** A cell's look: flags/text/background (d: its own, p: one of the palette, r: any). */
function lookOf(cell) {
  if (!cell) return '0/d/d';
  const flags = ['Bold', 'Dim', 'Italic', 'Underline', 'Blink', 'Inverse', 'Invisible', 'Strikethrough'];
  const set = flags.reduce((sum, name, i) => sum + (cell['is' + name]() ? 1 << i : 0), 0);
  const color = (which) =>
    cell[`is${which}Default`]() ? 'd' : (cell[`is${which}RGB`]() ? 'r' : 'p') + cell[`get${which}Color`]();
  return `${set}/${color('Fg')}/${color('Bg')}`;
}

/** Each row of the screen as runs of one look: "5x1/d/d 75x0/d/d". */
function looksOf(terminal) {
  const buffer = terminal.buffer.active;
  return Array.from({ length: terminal.rows }, (_, row) => {
    const line = buffer.getLine(buffer.baseY + row);
    const runs = [];
    for (let x = 0; x < terminal.cols; x++) {
      const look = lookOf(line && line.getCell(x));
      if (runs.length && runs[runs.length - 1].look === look) runs[runs.length - 1].count++;
      else runs.push({ look, count: 1 });
    }
    return runs.map((r) => `${r.count}x${r.look}`).join(' ');
  });
}

async function record(kind, seed) {
  const { start, steps } = sessionOf(kind, randomOf(seed * 7919 + 13));
  const scrollback = seed % 4 === 3 ? 30 : 1000;
  const terminal = new Terminal({ cols: start[0], rows: start[1], scrollback, allowProposedApi: true });
  terminal.loadAddon(new Unicode11Addon());
  terminal.unicode.activeVersion = '11';
  const recorded = [];
  for (const step of steps) {
    if (step.resize) terminal.resize(...step.resize);
    else await new Promise((done) => terminal.write(step.write, done));
    const buffer = terminal.buffer.active;
    const lines = Array.from({ length: buffer.length }, (_, i) =>
      buffer.getLine(i).translateToString(true).replace(/ +$/, ''),
    );
    const styled = kind === 'sgr' || kind === 'odd';
    recorded.push({
      ...step,
      x: buffer.cursorX,
      y: buffer.cursorY,
      base: buffer.baseY,
      lines,
      ...(styled ? { attrs: looksOf(terminal) } : {}),
    });
  }
  terminal.dispose();
  return { seed, start, scrollback, steps: recorded };
}

(async () => {
  const all = {};
  for (const kind of ['plain', 'ink', 'cursor', 'edit', 'wide', 'alt', 'sgr', 'odd']) {
    all[kind] = [];
    for (let seed = 0; seed < Number(sessions); seed++) all[kind].push(await record(kind, seed));
  }
  fs.writeFileSync(out, zlib.gzipSync(JSON.stringify(all), { level: 9 }));
})();
