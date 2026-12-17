# Daily Sudoku

Five new Sudoku puzzles every day, from Easy to Grandmaster. Every puzzle is timed, and your best times go on a leaderboard kept on your own device. Made with [Godot](https://godotengine.org) 4.7 in GDScript, with no imported art: the board, icons, confetti and sounds are all drawn or synthesised in code.

Runs on Windows, macOS, Linux, Android, iPhone and iPad, with mouse, keyboard or touch, in light or dark mode.

## Download

Get the latest build from the [Releases page](https://github.com/Xybr/daily-sudoku/releases/latest).

| Platform | File | Notes |
| --- | --- | --- |
| Windows (64-bit) | `DailySudoku-<version>-windows-x86_64.zip` | Unzip and run `DailySudoku.exe`. The exe isn't code-signed, so SmartScreen may warn the first time: choose **More info → Run anyway**. |
| macOS 10.13+ (Intel and Apple silicon) | `DailySudoku-<version>-macos.dmg` | Signed and notarized. Open the DMG and drag Daily Sudoku to Applications. |
| Linux (x86_64) | `DailySudoku-<version>-linux-x86_64.tar.gz` | `tar xzf DailySudoku-*-linux-x86_64.tar.gz` then run `DailySudoku/DailySudoku.x86_64`. |
| Android 7+ (64-bit ARM) | `DailySudoku-<version>-android.apk` | Open the APK on your phone and allow installs from that app when asked. New versions install over old ones and keep your progress. |

`SHA256SUMS.txt` on each release lists the checksums of the files.

The iPhone and iPad build isn't on the Releases page; it is built and installed from a Mac with Xcode.

## How to play

Fill the grid so every row, column and 3×3 box holds the digits 1 to 9 once each.

- **Five dailies**: Easy, Medium, Hard, Expert and Grandmaster. Everyone gets the same five puzzles on the same date. A puzzle you start before midnight can still be finished afterwards.
- **Select a cell, then a digit.** Placing a digit also highlights every copy of it on the board. With no cell selected, a digit on the pad just toggles that highlight. Dots under each pad digit fill in as you place it, ending in a check mark once all nine are on the board.
- **Mistakes** turn red straight away and add **30 seconds** to your time.
- **Hints** fill one cell for **60 seconds**: the selected cell, or the easiest one left.
- **Undo** and **Erase** are always free.
- **Pause** hides the board and stops the clock. The game also pauses when the window loses focus or the app goes to the background.
- Your score is playing time plus penalties. Each difficulty has its own leaderboard, which also tracks your streak of days played. Badges on the title screen show today's progress at a glance.
- **Settings** (the gear on the title screen, or from the pause screen): sound, vibration on phones, and theme (System, Light or Dark).

Progress is saved after every move, so you can close the game and carry on later.

### Keyboard

| Key | Action |
| --- | --- |
| Arrows / WASD | Move the cursor |
| 1-9 (top row or numpad) | Place a digit in the selected cell, or toggle that digit's highlight |
| Delete / Backspace | Erase the selected cell |
| Ctrl+Z | Undo |
| H | Hint |
| P / Space | Pause and resume |
| Esc | Deselect, or go back |
| L | Leaderboard (title screen) |
| S | Settings (title screen) |

On the leaderboard: Tab, Up / Down or 1-5 change the difficulty, Esc goes back.

## Building from source

You need [Godot 4.7](https://godotengine.org/download) (standard build, not .NET).

1. Clone the repository and open `project.godot` in Godot.
2. Press F5 to play.

To export, install the export templates (Editor → Manage Export Templates), then use **Project → Export**. The presets are Windows Desktop, Linux, macOS, Android and iOS. The macOS preset signs with the project's Developer ID; `tools/export_macos.sh` exports, notarizes and staples the DMG on a Mac. Android needs the Android SDK and a JDK 17 set in Editor Settings, and a release keystore passed in the `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `_USER` and `_PASSWORD` environment variables. Keystores are never committed.

### Tests

```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
```

The test runner exits with a non-zero code if anything fails. Add `-- --sample=30` to check the puzzle generator on 30 dates per difficulty instead of the default 10.

## Releasing

Releases are built by GitHub Actions ([`.github/workflows/release.yml`](.github/workflows/release.yml)). Pushing a version tag runs the tests, builds all four platforms, signs the Android and macOS builds, notarizes the macOS DMG, and publishes a GitHub release with notes generated from the commits:

```sh
git tag v1.1.0
git push origin v1.1.0
```

Tags must be `vMAJOR.MINOR.PATCH`. The workflow stamps that version into every platform (`tools/stamp_version.sh`) and sets the build number to MAJOR×10000 + MINOR×100 + PATCH, so v1.1.0 is Android version code 10100. A local Android build must use a higher version code than the last release, or it won't install over it.

You can also run the workflow by hand from the **Actions** tab (**Release → Run workflow**). It builds everything and attaches the files to the run as artifacts, without making a release.

### One-time setup: secrets

Add these in the repository under **Settings → Secrets and variables → Actions**. The `gh` commands below read files or prompt for the value, so nothing ends up in your shell history.

| Secret | What it is |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | The Android release keystore, base64 encoded |
| `ANDROID_KEYSTORE_PASSWORD` | The keystore's password (also used for the `dailysudoku` key) |
| `MACOS_CERT_P12_BASE64` | Your **Developer ID Application** certificate with its private key, exported as a .p12 and base64 encoded |
| `MACOS_CERT_PASSWORD` | The password you gave the .p12 when exporting it |
| `APPLE_ID` | The Apple ID email used for notarization |
| `APPLE_APP_PASSWORD` | An app-specific password for that Apple ID, made at [account.apple.com](https://account.apple.com) under Sign-In and Security |

Android, from PowerShell on Windows:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("path\to\dailysudoku-release.keystore")) | gh secret set ANDROID_KEYSTORE_BASE64
gh secret set ANDROID_KEYSTORE_PASSWORD
```

macOS, on the Mac. First export the certificate: open Keychain Access, find **Developer ID Application: …** under My Certificates, expand it so the private key is selected too, and choose **File → Export Items** as a .p12 with a password. Then:

```sh
base64 -i DeveloperID.p12 | gh secret set MACOS_CERT_P12_BASE64
gh secret set MACOS_CERT_PASSWORD
gh secret set APPLE_ID
gh secret set APPLE_APP_PASSWORD
rm DeveloperID.p12
```

The workflow only reads these in the jobs that sign, deletes the keystore and the temporary keychain when the job ends, and never writes them to the log.

### Updating Godot

The workflow downloads the Godot version set in `GODOT_VERSION` at the top of `release.yml`. Change it there when the project moves to a new Godot version.
