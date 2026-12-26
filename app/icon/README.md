# Note Duo's icon

`NoteDuo.icon` (Icon Composer) is the one source: a cat (`Assets/cat_fixed.svg`) on a blue
gradient. Edit it in Icon Composer (Xcode › Open Developer Tool), then run `scripts/icons.sh`.

- **iOS, iPadOS, macOS**: the `.icon` itself, referenced by both Xcode projects
  (`ASSETCATALOG_COMPILER_APPICON_NAME = NoteDuo`); the system draws its light, dark, tinted and
  clear looks.
- **Android 8+**: an adaptive icon (`android/res`): the gradient behind, the cat in front, and
  the cat again as the monochrome layer that Android 13+ tints (themed icons). The cat's path
  is `cat_fixed.svg`'s, 41.4 dp wide in the 108 dp layer (the .icon's 0.9), inside the 66 dp safe circle. Older Android
  takes the `mipmap-*/ic_launcher.png` pictures.
- **Windows**: `windows/app_icon.ico` (16–256 px). **Linux**: `linux/note_duo.png` (512 px).

The pictures are rendered from the `.icon` by `scripts/icons.sh` (Icon Composer's `ictool`,
ImageMagick), which also copies them into `app/android`, `app/windows` and `app/linux` once
those platform folders exist.
