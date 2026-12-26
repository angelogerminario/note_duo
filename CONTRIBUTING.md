# Contributing

Found a bug? Open an issue and tell me what you did and what went wrong. Add your system and the app's version, which is in
Settings › About. The error log is there too, and it often helps. It can have the names of your notes in it, so read it before you
paste it.

If it's a security problem, don't open an issue. [SECURITY.md](SECURITY.md) says where to send it.

## Pull requests

Small fixes can go straight in a pull request. For anything bigger, open an issue first so we can talk about it before you put time
into it.

I work on the app in a private repo and copy the code here with every version. If I accept your pull request, I add it there with
your name on it, and it shows up here with the next version. GitHub may say "closed" and not "merged" when that happens.

What you write stays yours. By sending a pull request you agree to this:

- You wrote it, or you're allowed to send it.
- It's published under AGPL 3 with the additions in [LICENSE-NOTES.md](LICENSE-NOTES.md).
- I (Angelo Germinario) may also publish it as part of Note Duo in app stores like Apple's, under the store's terms. The App Store's
  terms don't fit with the AGPL, so I need your OK for that.

If you add a package, a font or anything else someone else made, tell me where it's from and what its licence is. It has to fit with
AGPL 3.

## Running the tests

On a Mac, `scripts/test.sh` checks what you changed and `scripts/test.sh --all` checks everything. Some of the git tests need
`git-crypt` (`brew install git-crypt`) and are skipped if you don't have it. For the tests in the iOS simulator, put its id in
`scripts/local.env` as `SIM_ID=…` and run `scripts/test-ui.sh`.

On Linux and Windows:

```sh
flutter analyze --fatal-infos
bash scripts/package-tests.sh
cd app && flutter test
```

## About the code

[ARCHITECTURE.md](ARCHITECTURE.md) shows where things are. A few things I'd ask you to stick to:

- Don't rebuild a note from parsed Markdown. Change only the piece of text you need to, so the rest of the file stays exactly as it
  was.
- Obsidian has to be able to open everything the app writes. If you change a file format, update
  [docs/formats](docs/formats/FILE_FORMATS.md) as well.
- The packages in `packages/` don't use Flutter, except `duo_ui`. The tests fail if an import is in the wrong place.
- Run slow work in an isolate, or the app stutters.
- Take colors and spacing from the theme.
- Add tests for new logic, with made-up notes. Please don't test exact sizes and margins, they change a lot.
- Keep files under 400 lines or so.
- Format new files with `dart format -l 110`. Some old files are formatted differently, leave those as they are, and
  `third_party/xterm` too.

Some comments say things like `(internal 1340)`. Those numbers point to my own notes and you can ignore them. If a comment makes no
sense without them, open an issue and I'll fix it.
