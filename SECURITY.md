# Security policy

## Supported versions

Only the latest release of Old Brain Fix gets security fixes: the Android app, the iPhone app
and the desktop app for Linux, Windows and macOS.

## Reporting a vulnerability

Report it privately through GitHub's
[private vulnerability reporting](https://github.com/paxel/oldbrainfix/security/advisories/new)
(the repository's **Security** tab, **Report a vulnerability**). Do not open a public issue, pull
request or discussion for it.

Describe what an attacker gains, for example: Notes, Backups, bundle files or Sent Items that
someone other than their owner or receiver can read; a Paired Device, a shared folder or a Pack
that brings in, changes or deletes another person's entries; a file that crashes or hangs the
app when it is opened or imported; data that leaves the device without the user asking for it.
Include the app, its version and the steps to reproduce it.

The report and its fix are discussed in that advisory, which stays private until a release with
the fix is out.

## What is already checked

The repository is held to the standard of [paxel/gates](https://github.com/paxel/gates): CodeQL,
OpenSSF Scorecard, SonarQube Cloud, the OSV gate on every locked dependency and on the
whisper.cpp submodule, the alert gate before every release, strict Rust and Dart lints, a
coverage ratchet and weekly fuzzing. Their findings are the repository's code scanning alerts
and the SonarQube Cloud project's issues; a report does not need to repeat them.

The keys, secrets and certificates in the tests and in `desktop/fixtures` are test values and
not a leak.
