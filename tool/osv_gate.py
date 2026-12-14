"""Decides whether OSV-Scanner's findings stop CI or a release (#231).

OSV-Scanner writes its findings as JSON (`--format json --output-file`);
this lists every one and fails on a known vulnerability. A notice that a
crate is unmaintained (RustSec's informational "unmaintained", no
vulnerability described) is listed but does not fail. Advisories ignored
in an osv-scanner.toml beside a lockfile are not in the JSON at all. A git
submodule (third_party/whisper.cpp, #247) is found by its commit, without
a name or version; it is listed as that commit.

    python3 tool/osv_gate.py osv-results.json [osv-scanner.toml]

The scanner reads an osv-scanner.toml only beside a lockfile, and the
submodule's commit is found through .git, where no such file can lie. So
the [[IgnoredVulns]] of the osv-scanner.toml given second apply to a
submodule's commit here: until their ignoreUntil (or effectiveUntil) date
it is listed as accepted, with its reason, and does not fail; from that
day on it fails again.

Exit 0: nothing blocks. Exit 1: a vulnerability. Exit 2: no readable
results, so the scan itself failed.
"""

import datetime
import json
import sys
import tomllib


def unmaintained(vuln):
    """True when every affected entry is an informational unmaintained notice."""
    affected = vuln.get("affected") or []
    if not affected:
        return False
    return all(
        (entry.get("database_specific") or {}).get("informational") == "unmaintained"
        for entry in affected
    )


def accepted_commits(path, today):
    """{id: reason} of the IgnoredVulns in the toml at path still in date."""
    if path is None:
        return {}
    with open(path, "rb") as f:
        entries = tomllib.load(f).get("IgnoredVulns") or []
    accepted = {}
    for entry in entries:
        until = entry.get("ignoreUntil") or entry.get("effectiveUntil")
        if isinstance(until, datetime.datetime):
            until = until.date()
        if isinstance(until, datetime.date) and today <= until:
            accepted[entry.get("id")] = entry.get("reason", "")
    return accepted


def findings(results):
    """(blocks, id, package, version, lockfile, summary) per vulnerability."""
    rows = []
    for result in results.get("results") or []:
        source = (result.get("source") or {}).get("path", "?")
        for package in result.get("packages") or []:
            info = package.get("package") or {}
            name, version = info.get("name") or "?", info.get("version") or "?"
            if not info.get("name") and info.get("commit"):
                name, version = "commit", info["commit"]
            for vuln in package.get("vulnerabilities") or []:
                rows.append(
                    (
                        not unmaintained(vuln),
                        vuln.get("id", "?"),
                        name,
                        version,
                        source,
                        vuln.get("summary", ""),
                    )
                )
    return rows


def main(argv, today=None):
    if len(argv) not in (2, 3):
        print(
            "usage: osv_gate.py <osv-scanner json> [osv-scanner.toml]",
            file=sys.stderr,
        )
        return 2
    try:
        accepted = accepted_commits(
            argv[2] if len(argv) == 3 else None,
            today or datetime.date.today(),
        )
    except (OSError, ValueError) as error:
        print(f"no readable exceptions: {error}", file=sys.stderr)
        return 2
    try:
        with open(argv[1], encoding="utf-8") as f:
            results = json.load(f)
    except (OSError, ValueError) as error:
        print(f"no OSV-Scanner results: {error}", file=sys.stderr)
        return 2
    rows = findings(results)
    blocking = 0
    for blocks, vid, name, version, source, summary in rows:
        kind = "VULNERABILITY" if blocks else "unmaintained, reported only"
        if blocks and name == "commit" and vid in accepted:
            blocks = False
            kind = f"accepted ({accepted[vid]})"
        print(f"{kind}: {vid} {name} {version} in {source}: {summary}")
        blocking += blocks
    print(f"{len(rows)} findings, {blocking} of them blocking")
    return 1 if blocking else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
