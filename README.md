# Note Duo

A notes app I'm making for phones, tablets and computers. Notes are plain Markdown files in a folder, and it's the same format
Obsidian uses, so you can use both apps on the same folder.

Besides notes it does canvases you can draw on, PDFs you can write on, to-dos, a calendar, flashcards and Kanban boards. The Mac,
Windows and Linux versions also have a terminal. You don't need an account. If you want your notes on more than one device, it syncs
them through your own Git repo, and it can encrypt them.

## How to install

**Mac** (macOS 15 or newer): [download it here](https://github.com/angelogerminario/note_duo/releases).

**iPhone and iPad** (iOS 27): it works, but it's not in the App Store, so you have to [build it yourself](#building-it).

**Windows** (10 or newer), experimental:
[download the setup or the .zip](https://github.com/angelogerminario/note_duo/releases/latest). It isn't signed, so Windows warns you before the first start.

**Linux** (Debian 13, Ubuntu 24.04 or newer), experimental:
[download the .deb or the .tar.gz](https://github.com/angelogerminario/note_duo/releases/latest).

**Android**, experimental: you have to [build it yourself](#building-it) too.

I've only run the Android one in an emulator, and nobody has really used the Windows and Linux ones yet. If
you try one, back up your notes first and open an issue to tell me how it went. Some things are missing there:

- None of the three can read handwriting.
- On Android you can't paste pictures or drop files from other apps.
- Linux can't play videos or lock a vault, and you only get notifications while the app is open.

## Building it

Install [Flutter](https://docs.flutter.dev/get-started/install), the exact version in `.flutter-version` (the scripts won't run with
another one). Then run `flutter pub get` in this folder. The first build takes longer because it downloads PDFium and SQLite.

**Linux** (Debian 13, Ubuntu 24.04 or newer)

```sh
sudo apt-get install $(grep -v '^#' app/linux/packages.txt)
bash scripts/build-app.sh linux
```

You'll find the app in `app/build/linux/x64/release/bundle`, or `arm64` instead of `x64` on ARM. Run `note_duo` from there, or run
`install.sh` to get it in your app menu (`install.sh --remove` undoes that). If you'd rather have a `.deb`, run
`bash scripts/package-linux.sh` after the build and look in `app/build/linux/packages`. The `.deb` puts new versions in
`~/.local/share/note-duo-app`. Delete that folder too if you uninstall it.

On another distro you need the same libraries, they're listed in `app/linux/packages.txt`.

**Windows**

You need Visual Studio 2022 with "Desktop development with C++" and ATL. Run this in Git Bash:

```sh
bash scripts/build-app.sh windows
```

The app ends up in `app/build/windows/x64/runner/Release`. With [Inno Setup](https://jrsoftware.org/isdl.php)
installed, `bash scripts/package-windows.sh` makes a setup and a `.zip` of it.

**Android**

With the Android SDK installed:

```sh
bash scripts/build-app.sh android
```

The APK is in `app/build/app/outputs/flutter-apk`. It only runs on 64-bit ARM phones, which is nearly all of them now.

**Mac, iPhone and iPad**

You need a Mac with Xcode 27. `scripts/run-mac.sh` builds the Mac app and opens it, `scripts/build-app.sh sim` builds for the iOS
simulator.

You have to sign the app with your own Apple team. For the Mac, put your team in `app/macos/Runner/Configs/AppInfo.xcconfig`. For
a real iPhone, open `app/ios/Runner.xcworkspace` in Xcode and set your team and a bundle id of your own.

## Helping out

[CONTRIBUTING.md](CONTRIBUTING.md) is about bugs and pull requests, and [ARCHITECTURE.md](ARCHITECTURE.md) explains the code. The
files the app writes are described in [docs/formats](docs/formats/FILE_FORMATS.md). If you found a security problem, please read
[SECURITY.md](SECURITY.md) before you post it anywhere.

## Licence

[AGPL 3](LICENSE). If you share a changed version, or let people use one over a network, you have to share its code too, under the
same licence, and give it another name and icon. The details are in [LICENSE-NOTES.md](LICENSE-NOTES.md), with a list of the
things in here that other people made.
