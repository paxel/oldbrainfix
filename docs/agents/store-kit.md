# Store kit

Project file for the `store-kit` skill: the ids, paths and terms it reads on
every release.

## Stores

- Google Play: `io.github.paxel.oldbrainfix`. The tag pipeline uploads the
  bundle to the internal track; promotion is done in the Play Console.
- App Store: the app record for bundle id `io.github.paxel.oldbrainfix`
  (the same id as the Android package), Apple id `6830820925`
  (<https://apps.apple.com/app/id6830820925>, live since 0.5.1), SKU
  `oldbrainfix`, iOS 26 and newer, iPhone and iPad (obf-1149). The tag
  pipeline uploads each build to TestFlight once the Apple secrets exist
  (`docs/agents/ios-release.md`); a manual dispatch with `publish` and
  `submit_app_store` also submits it for App Store review with the
  listing below (#245), a tag never does. Until the first App Store
  release the app reaches testers through TestFlight only.
- F-Droid: the tag pipeline copies `fastlane/metadata/android/` into the
  repo's F-Droid metadata, screenshots included.

## Tag pipeline

A release is tested and tagged on its release branch (obf-1267): the
pull request `release/X.Y.Z` into `summer` runs CI, CodeQL, iOS and the
site build (pull requests run them; of the pushes only a merge into
`summer` runs CI, once, for SonarQube Cloud's view of `summer`, obf-1292;
CodeQL and Scorecard analyse `summer` weekly and by hand), the tag goes on that
branch's head while the pull request is open, and the merge into `summer`
comes after the release. A tag on the head of an open pull request, or on
`summer`'s merge of a pull request whose head commit has the same tree,
whose head passed every check, runs the release's two test gates without
their tests (#234): that tree passed them already. Any other tag, one the
Actions button makes on a commit that never was a pull request included,
runs them in full. The cheap checks run on every tag: tag and versions,
the CHANGELOG section, the release notes record and the bundled What's
new, OSV, the whisper.cpp pin and the open CodeQL alerts of `summer` and of
the tag's pull request. The jobs that publish wait for SonarQube Cloud's
quality gate of the tagged commit, up to 75 minutes while the pull
request's analysis runs, and stop when it fails.

## Before the release pull request

The store kit is done on the release branch, before its pull request is
called green, never after the tag:

1. `python3 ~/.claude/skills/store-kit/scripts/live.py --package
   io.github.paxel.oldbrainfix --bundle io.github.paxel.oldbrainfix`: the
   live versions.
2. `docs/release-notes-<version>.md` for every change of the release, and
   the listing edits put to the user, or the user's answer that there are
   none; `check.py` passes.
3. The store frames regenerated where a screen on them changed, and the
   console steps naming exactly those frames.
4. `python3 tool/whats_new.py --bundle --require <version>` and
   `python3 tool/store_release.py appstore docs/release-notes-<version>.md`
   write the bundled What's new and the App Store's What's New files.
5. `python3 tool/store_release.py frames docs/release-notes-<version>.md
   <last tag>` passes, and both kit pages are published.

The tag pipeline checks 4 and 5 again and stops on a difference.

## Locales

`en-US` and `de-DE`, from `lib/l10n/app_en.arb` and `lib/l10n/app_de.arb`,
in Google Play and in App Store Connect alike.

## Paths

- Listing texts: `fastlane/metadata/android/<locale>/` (`title.txt`,
  `short_description.txt`, `full_description.txt`).
- App Store listing texts (#245): `fastlane/metadata/ios/<locale>/`,
  where fastlane `deliver` reads them: `name.txt`, `subtitle.txt`,
  `promotional_text.txt`, `keywords.txt`, `description.txt`,
  `support_url.txt`, `marketing_url.txt`, `privacy_url.txt`, and
  `release_notes.txt` (What's New), empty until a release writes it;
  `deliver` skips it while empty and on the first version. Next to the
  locales: `copyright.txt`, `primary_category.txt` and
  `review_information/notes.txt`, the App Review notes, the same text
  as the block in `docs/agents/app-review-notes.md`. The App Store
  blocks of a release notes record (`appstore_name`,
  `appstore_subtitle_*`, `appstore_promo_*`, `appstore_keywords_*`,
  `appstore_desc_*`, `appstore_privacy_url_*`) start from these files,
  word for word, as the live listing; an accepted edit goes back into
  the file. The `appstore_whatsnew_*` blocks go into `release_notes.txt`
  before a submission. `python3 tool/appstore_listing.py` checks the
  limits (keywords and review notes in bytes), the keywords' commas, the
  URLs and that no text names another mobile platform; CI runs its
  tests.
- App Privacy answers: `docs/agents/app-privacy.md`. App Review notes
  and the export-compliance answer: `docs/agents/app-review-notes.md`.
- Release notes record: `docs/release-notes-<version>.md`. The tag pipeline
  takes What's new for Google Play and F-Droid from its `play_notes_en` and
  `play_notes_de` blocks, word for word, and refuses a tag without them.
  The same blocks are the in-app "What's new in X.Y.Z" Note (#180, ADR
  0042), which both apps bundle from `assets/help/whats_new.json`: once the
  record is written, run `python3 tool/whats_new.py --bundle` and commit the
  file with it. The tag pipeline refuses a tag whose version the bundle
  lacks, and CI one whose bundle is not current. Write the notes as a Note
  reads them too: an update's user sees them in the app, not only in Play.
- Privacy policy: https://paxel.github.io/oldbrainfix/en/reference/privacy-policy.html
  and https://paxel.github.io/oldbrainfix/de/reference/privacy-policy.html.

## Screenshots

Generator: `test/screenshots/screenshots_test.dart`, skipped in normal runs.

```sh
flutter test test/screenshots --run-skipped --concurrency=1 --plain-name 'store screenshots'
```

It writes phone frames, 1080 × 1920, per locale to
`fastlane/metadata/android/<locale>/images/phoneScreenshots/`, where Play
and F-Droid both take them. `docs/screenshots/play` links to
`fastlane/metadata/android`, so the release notes file names a frame as
`play/<locale>/images/phoneScreenshots/<file>`.

| # | File            | What is on it                                                                            |
|---|-----------------|------------------------------------------------------------------------------------------|
| 1 | `1-agenda.png`  | Agenda: today's Routines, two Frogs, the Unsorted banner                                 |
| 2 | `2-capture.png` | The quick note with its text, the Nudge buttons and Open in the editor                   |
| 3 | `3-diary.png`   | An Area's diary of Note cards in full                                                    |
| 4 | `4-editor.png`  | Note editor: Undo, Redo and Find in the bar, dated parts, the groups This Note, Add, Share |
| 5 | `5-fan.png`     | The "+" fanned out: Text, Voice, Photo, Gallery, Paste, File                             |
| 6 | `6-alarm.png`   | Alarm ring screen with Done and Snooze                                                   |
| 7 | `7-history.png` | Routine history with Streak and Adherence                                                |
| 8 | `8-dark.png`    | Agenda in the dark theme, scrolled to the rest of the week                               |

The same run writes Play's 10" tablet frames (obf-1150), 1440 × 2560
(900 × 1600 at 1.6, 9:16 as Play's screenshots are), per locale to
`fastlane/metadata/android/<locale>/images/tenInchScreenshots/`, the same
eight scenes in the big screen's layout (obf-1148): the sidebar beside the
list, the diary reached through the sidebar, the Note editor as a dialog
over it. They are uploaded in the Play Console as the 10-inch tablet
screenshots. The Play steps of a release record name them as "replace
tablet screenshots N…", apart from the phone's "replace phone
screenshots N…".

Feature graphic (1024 × 500) and hi-res icon (512 × 512) are uploaded in
the Play Console by hand.

### App Store

The same generator draws the App Store's frames (#244), skipped in normal
runs too:

```sh
flutter test test/screenshots --run-skipped --concurrency=1 --plain-name 'iphone screenshots'
```

It writes eight frames per locale, 1320 × 2868, to
`fastlane/metadata/ios/<locale>/screenshots/iphone-6.9/`, where they are
uploaded in App Store Connect by hand. They show the app as on iOS: the
iOS platform (the Cupertino back arrow on pushed pages), the iPhone 16
Pro Max's safe area (440 × 956 points at 3), and opaque PNGs without an
alpha channel, which App Store Connect refuses. Roboto stands in for
Apple's system font, which cannot be loaded outside Apple's systems. The
release job's `appstore-screenshots` renders the same frames and attaches
them to the run as the artifact `appstore-screenshots`; they come from
the Flutter test, not the iOS simulator.

Sizes, from Apple's
[screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications)
(read 2026-11-05):

| Display (Apple's name)                         | Portrait sizes                        | Here                      |
|------------------------------------------------|---------------------------------------|---------------------------|
| iPhone with Dynamic Island (large), 6.9"       | 1320 × 2868, 1290 × 2796, 1260 × 2736 | 1320 × 2868, `iphone-6.9` |
| iPhone with Face ID (large), 6.5"              | 1284 × 2778, 1242 × 2688              | scaled by Apple           |
| iPhone with Dynamic Island (medium), 6.3"/6.1" | 1206 × 2622, 1179 × 2556              | scaled by Apple           |
| Smaller iPhones                                | down to 640 × 1136                    | scaled by Apple           |
| iPad 13"                                       | 2064 × 2752, 2048 × 2732              | 2064 × 2752, `ipad-13`    |

- Apple requires at least one screenshot for the iPhone with Dynamic
  Island (medium); "you only need to provide screenshots for the highest
  required resolution" and App Store Connect scales them down. A missing
  medium size takes the Face ID (large) screenshots, and a missing
  Face ID (large) size the Dynamic Island (large) ones, so the one set at
  1320 × 2868 covers every iPhone.
- Up to 10 screenshots per size, PNG or JPEG, no alpha channel.
- iPad frames: the app runs on the iPhone and the iPad
  (`TARGETED_DEVICE_FAMILY = "1,2"` for the app and both extensions,
  obf-1149; iPhone only before, #236), so App Store Connect asks for
  iPad 13" screenshots as well. The same run of 'iphone screenshots'
  writes them (obf-1150), 2064 × 2752 (the 13" iPad Pro's 1032 × 1376
  points at 2, with its status bar and home indicator), opaque, to
  `fastlane/metadata/ios/<locale>/screenshots/ipad-13/`: the same
  eight files as the iPhone's in the big screen's layout (obf-1148),
  the Note editor as a dialog over the list. The release job's
  `appstore-screenshots` artifact carries them with the iPhone's. The
  App Store steps of a release record name them as "Replace iPad frames
  N…", apart from the iPhone's "Replace frames N…".
- iPhone Duo (1398 × 2034 outer, 2007 × 2853 inner) is required from
  April 2027 for apps built with the iOS 27.1 SDK or later; no frames for
  it yet.

| # | File             | What is on it                                                                                |
|---|------------------|----------------------------------------------------------------------------------------------|
| 1 | `1-agenda.png`   | as Play's 1                                                                                  |
| 2 | `2-capture.png`  | as Play's 2                                                                                  |
| 3 | `3-diary.png`    | as Play's 3, with the Cupertino back arrow                                                   |
| 4 | `4-editor.png`   | as Play's 4, with the Cupertino back arrow                                                   |
| 5 | `5-fan.png`      | as Play's 5                                                                                  |
| 6 | `6-routines.png` | All Routines and Reminders; the iPhone has no alarm ring screen, AlarmKit's own screen rings |
| 7 | `7-history.png`  | as Play's 7, with the Cupertino back arrow                                                   |
| 8 | `8-dark.png`     | as Play's 8                                                                                  |

The app icon comes from the build (`ios/Runner/Assets.xcassets`); App
Store Connect needs no separate one.


## Kit pages

The two pages `store-kit` publishes on every release, updated in place:

- Play Kit: <https://claude.ai/artifact/Ds5iewxVwTLoPwAWFbpWiJ>
- App Store Kit: <https://claude.ai/artifact/PvZUte3cRrwyoHg2feLj1T>

## Glossary

| English        | arb key             |
|----------------|---------------------|
| Note           | `noteTitle`         |
| Areas          | `areasTitle`        |
| Topic          | `topicChoice`       |
| Routine        | `routine`           |
| Reminder       | `reminder`          |
| Unsorted       | `unsorted`          |
| Streak         | `streakHeading`     |
| Adherence      | `adherenceHeading`  |
| Importance     | `importance`        |
| Snooze         | `snooze`            |
| Missed         | `missedTitle`       |
| Trash          | `trashTitle`        |
| Backups        | `backupsTitle`      |
| Profile        | `profileTitle`      |
| Nudges         | `settingsNudges`    |
| Quiet Hours    | `quietHours`        |
| Re-nag         | `renagHeading`      |
| Recovery Sheet | `backupSheetTitle`  |
| App Lock       | `appLock`           |
| Escalation     | `escalationHeading` |
