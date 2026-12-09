#!/usr/bin/env bash
# Coverage (#232, obf-1252): runs the tests with coverage and writes the
# LCOV file of each part of coverage-floors.toml, coverage/<part>.lcov at
# the repository root, where the ratchet of paxel/gates reads them.
#
#   tool/coverage.sh [rust-core] [rust-gui] [dart-core] [flutter-app]
#
# No part named runs all four. A failing test stops the script.
#
#   rust-core    cargo llvm-cov, the core crate's own tests (with
#                oldbrainfix-l10n, as its tests are always built)
#   rust-gui     cargo llvm-cov, the GUI crate's own tests; needs the GUI
#                test libraries (ALSA, a Vulkan driver)
#   dart-core    flutter test --coverage in packages/oldbrainfix_core, as
#                paxel/gates dart.yml measures it
#   flutter-app  flutter test --coverage at the root, as dart.yml does
#
# CI measures the Dart parts with dart.yml and the Rust parts with this
# script, then checks the floors. Locally, GATES=<a paxel/gates checkout>
# also runs its coverage_ratchet.py without --check: a part below its floor
# fails, a part that rose raises its floor in coverage-floors.toml and its
# badge in .github/badges/, for the user to commit.
#
# Needs cargo-llvm-cov and the llvm-tools-preview rustup component for the
# Rust parts. COVERAGE_JOBS=N limits the test and build parallelism (for a
# shared machine); unset leaves each tool's default.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"

parts=("$@")
[ ${#parts[@]} -gt 0 ] || parts=(rust-core rust-gui dart-core flutter-app)

jobs=${COVERAGE_JOBS:-}

rust() {
  local part=$1
  shift
  # cargo-llvm-cov leaves out files named tests.rs by default; the tests
  # live in such files (so that CodeQL can skip them) and count here as
  # they did inline, which the floors were set on. The other crates, the
  # dependencies and target/ are left out by coverage-floors.toml.
  (cd desktop && cargo llvm-cov --locked ${jobs:+-j "$jobs"} "$@" \
    --no-default-ignore-filename-regex \
    --lcov --output-path "$root/coverage/$part.lcov")
}

mkdir -p coverage
for part in "${parts[@]}"; do
  case $part in
    rust-core)
      rust rust-core -p oldbrainfix-core -p oldbrainfix-l10n
      ;;
    rust-gui)
      rust rust-gui -p oldbrainfix-gui
      ;;
    dart-core)
      (cd packages/oldbrainfix_core && flutter test ${jobs:+--concurrency="$jobs"} --coverage)
      cp packages/oldbrainfix_core/coverage/lcov.info coverage/dart-core.lcov
      ;;
    flutter-app)
      flutter test ${jobs:+--concurrency="$jobs"} --coverage
      cp coverage/lcov.info coverage/flutter-app.lcov
      ;;
    *)
      echo "unknown part: $part" >&2
      exit 2
      ;;
  esac
done

if [ -n "${GATES:-}" ]; then
  set --
  for part in "${parts[@]}"; do set -- "$@" --part "$part"; done
  python3 "$GATES/scripts/coverage_ratchet.py" --floors coverage-floors.toml "$@"
fi
