<p align="center">
  <img src="site/assets/icon.png" width="128" alt="Old Brain Fix icon"/>
</p>

<h1 align="center">Old Brain Fix</h1>

<div align="center">

[![CI](https://github.com/paxel/oldbrainfix/actions/workflows/ci.yml/badge.svg?branch=summer)](https://github.com/paxel/oldbrainfix/actions/workflows/ci.yml)
[![Security](https://github.com/paxel/oldbrainfix/actions/workflows/security.yml/badge.svg?branch=summer)](https://github.com/paxel/oldbrainfix/actions/workflows/security.yml)
[![CodeQL](https://github.com/paxel/oldbrainfix/actions/workflows/codeql.yml/badge.svg?branch=summer)](https://github.com/paxel/oldbrainfix/actions/workflows/codeql.yml)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/paxel/oldbrainfix/badge)](https://scorecard.dev/viewer/?uri=github.com/paxel/oldbrainfix)
[![Quality Gate Status](https://sonarcloud.io/api/project_badges/measure?project=paxel_oldbrainfix&metric=alert_status)](https://sonarcloud.io/summary/new_code?id=paxel_oldbrainfix)
[![Coverage Rust core](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fpaxel%2Foldbrainfix%2Fsummer%2F.github%2Fbadges%2Fcoverage-rust-core.json)](coverage-floors.toml)
[![Coverage Rust GUI](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fpaxel%2Foldbrainfix%2Fsummer%2F.github%2Fbadges%2Fcoverage-rust-gui.json)](coverage-floors.toml)
[![Coverage Dart core](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fpaxel%2Foldbrainfix%2Fsummer%2F.github%2Fbadges%2Fcoverage-dart-core.json)](coverage-floors.toml)
[![Coverage Flutter app](https://img.shields.io/endpoint?url=https%3A%2F%2Fraw.githubusercontent.com%2Fpaxel%2Foldbrainfix%2Fsummer%2F.github%2Fbadges%2Fcoverage-flutter-app.json)](coverage-floors.toml)
[![Fuzz](https://github.com/paxel/oldbrainfix/actions/workflows/fuzz.yml/badge.svg?branch=summer)](https://github.com/paxel/oldbrainfix/actions/workflows/fuzz.yml)
[![Release](https://img.shields.io/github/v/release/paxel/oldbrainfix)](https://github.com/paxel/oldbrainfix/releases)
[![License](https://img.shields.io/badge/license-MIT%20OR%20Apache--2.0-blue)](LICENSE-MIT)
[![panic-free](https://img.shields.io/badge/panic--free-linted-success)](desktop/Cargo.toml)
[![unsafe](https://img.shields.io/badge/unsafe-FFI%20only-success)](desktop/Cargo.toml)

[![F-Droid repository](https://img.shields.io/badge/F--Droid-paxel.github.io-1976D2?logo=f-droid)](https://paxel.github.io/fdroid/)
[![docs](https://img.shields.io/badge/docs-paxel.github.io-informational)](https://paxel.github.io/oldbrainfix/)
[![platforms](https://img.shields.io/badge/platforms-Android%20%7C%20Windows%20%7C%20macOS%20%7C%20Linux-informational)](https://paxel.github.io/oldbrainfix/)

</div>

<p align="center">
  A note and reminder app for Android and the iPhone, with a desktop app for Linux, Windows and macOS.<br/>
  No account, no server. Free and open source.
</p>

---

You capture Notes as text, photo or voice and file them into Areas and Topics.
Routines and Reminders ring at the exact minute and repeat until you mark them
Done. Your phone and your computer sync over your local network or through a
shared folder. All your data stays on your own devices. When you use Ask, the
app sends your question, and the Notes the model reads, to the AI provider you
entered.

The documentation, in English and German, is at
**[paxel.github.io/oldbrainfix](https://paxel.github.io/oldbrainfix/)**.
The user guide starts at [paxel.github.io/oldbrainfix/en/guide](https://paxel.github.io/oldbrainfix/en/guide/).

Old Brain Fix is a work in progress. The domain language is in
[CONTEXT.md](CONTEXT.md), the decisions are in [docs/adr](docs/adr), and the
plan is in the GitHub issues.

## Install

| Platform | Install                                                                                                                                                                                    |
|----------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Android  | [Google Play](https://play.google.com/store/apps/details?id=io.github.paxel.oldbrainfix), the F-Droid repository `https://paxel.github.io/fdroid/repo`, or the APK from the latest release |
| iPhone   | [App Store](https://apps.apple.com/app/id6830820925), iOS 26 or newer                                                                                                                      |
| Linux    | `brew install paxel/tap/oldbrainfix`, or the `.deb`, `.rpm` or `.AppImage` from the latest release                                                                                         |
| macOS    | `brew install --cask paxel/tap/oldbrainfix`, or the `.dmg` from the latest release                                                                                                         |
| Windows  | `scoop bucket add paxel https://github.com/paxel/scoop-bucket`, then `scoop install paxel/oldbrainfix`, or the `.zip`                                                                      |

The macOS app is not signed with an Apple Developer certificate, so macOS
refuses it on the first start. To start it anyway, choose Open Anyway in System
Settings, Privacy & Security. The [install page](https://paxel.github.io/oldbrainfix/en/reference/install.html)
explains each platform step by step, including where to type the commands.

## License

Old Brain Fix is dual-licensed: you may use it under [Apache-2.0](LICENSE-APACHE)
or [MIT](LICENSE-MIT), at your option.

The apps ship or download third-party components, such as the PP-OCRv6 text
recognition models (Apache-2.0) and OpenAI's Whisper speech model (MIT).
[THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) lists every one of them with
its licence. The full texts are in [licenses/](licenses) and in each app's
open-source licences.
