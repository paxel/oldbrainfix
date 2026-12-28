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

Old Brain Fix is an app for notes and reminders. You save what comes to mind:
typed, as a photo or spoken. Each of these is a Note. You sort your Notes into
Areas, such as Household or Work, and inside an Area into Topics, such as
Kitchen.

The app reminds you of things you have to do, at the exact minute: once, or
regularly, such as every morning for your pills. It rings again and again
until you tick the thing off as done.

## Where your data stays

Your Notes stay on your phone and your computer. You need no account, and
nothing is stored with us. There is one exception, and only if you set it up
yourself: "Ask". There you ask a question about your Notes, and an AI answers:
a program that reads text and writes answers. This AI is not part of the app. It runs at a provider on the internet, which is
a company that runs such an AI. You choose the provider yourself. To answer,
the AI searches your Notes. Your question and every Note it opens on the way
go to that provider. That can be many Notes. What the provider does with what it
receives is up to the provider; read its terms before you choose it. If you do not set up "Ask",
nothing leaves your phone.

## Help

The help pages, in English and German, are on the
**[Old Brain Fix help site](https://paxel.github.io/oldbrainfix/)**.
The [guide](https://paxel.github.io/oldbrainfix/en/guide/) shows each task in
short steps, for the phone and for the computer.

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

## For developers

Old Brain Fix is a work in progress. The domain language is in
[CONTEXT.md](CONTEXT.md), the decisions are in [docs/adr](docs/adr), and the
plan is in the GitHub issues.

## License

Old Brain Fix is dual-licensed: you may use it under [Apache-2.0](LICENSE-APACHE)
or [MIT](LICENSE-MIT), at your option.

The apps ship or download third-party components, such as the PP-OCRv6 text
recognition models (Apache-2.0) and OpenAI's Whisper speech model (MIT).
[THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md) lists every one of them with
its licence. The full texts are in [licenses/](licenses) and in each app's
open-source licences.
