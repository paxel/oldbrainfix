import os
import subprocess
import sys
import tempfile
import unittest

from whats_new import BUNDLE, LIMIT, ROOT, bundle, bundle_text, guide_links, whats_new, write_bundle

NOTES = """# Release notes 0.2.0

<!-- block id=play_notes_en limit=500 lang=en title="Release notes, en-US" where="Production release" -->
```
Added
• First thing.
```

<!-- block id=play_notes_de limit=500 lang=de title="Versionshinweise, de-DE" where="Production release" -->
```
Neu
• Erstes Ding.
```

<!-- block id=tester_notes limit=4000 lang=en title="What to test" where="Play internal and closed testing" -->
```
What to test
```
""".splitlines(keepends=True)


class WhatsNewTest(unittest.TestCase):
    def test_the_block_of_the_language_word_for_word(self):
        self.assertEqual(whats_new("en", NOTES), "Added\n• First thing.")
        self.assertEqual(whats_new("de", NOTES), "Neu\n• Erstes Ding.")

    def test_a_missing_language_fails(self):
        with self.assertRaises(ValueError):
            whats_new("fr", NOTES)

    def test_an_empty_block_fails(self):
        empty = ["<!-- block id=play_notes_en lang=en -->\n", "```\n", "```\n"]
        with self.assertRaises(ValueError):
            whats_new("en", empty)

    def test_a_block_over_the_limit_fails(self):
        long = ["<!-- block id=play_notes_en lang=en -->\n", "```\n", "x" * (LIMIT + 1) + "\n", "```\n"]
        with self.assertRaises(ValueError):
            whats_new("en", long)

    def test_the_command_writes_a_block_of_the_limit_without_a_newline(self):
        # Google Play counts a trailing newline and refuses 501 characters.
        notes = ["<!-- block id=play_notes_de lang=de -->\n", "```\n", "x" * LIMIT + "\n", "```\n"]
        with tempfile.NamedTemporaryFile("w", suffix=".md", encoding="utf-8", delete=False) as f:
            f.writelines(notes)
        self.addCleanup(os.unlink, f.name)
        script = os.path.join(os.path.dirname(os.path.abspath(__file__)), "whats_new.py")
        out = subprocess.run([sys.executable, script, f.name, "de"], capture_output=True, text=True, check=True)
        self.assertEqual(out.stdout, "x" * LIMIT)


if __name__ == "__main__":
    unittest.main()


class BundleTest(unittest.TestCase):
    """The What's new both apps bundle as Notes (#180)."""

    def folder(self, files):
        docs = tempfile.TemporaryDirectory()
        self.addCleanup(docs.cleanup)
        for name, text in files.items():
            with open(os.path.join(docs.name, name), "w", encoding="utf-8") as f:
                f.write(text)
        return docs.name

    def test_every_release_after_0_3_1_with_both_languages(self):
        text = "".join(NOTES)
        docs = self.folder({
            "release-notes-0.3.1.md": text,
            "release-notes-0.4.0.md": text,
            "release-notes-0.10.0.md": text,
            "hardware-buttons.md": "# Buttons",
        })
        notes = {"en": "Added\n• First thing.", "de": "Neu\n• Erstes Ding."}
        self.assertEqual(bundle(docs), {"0.4.0": notes, "0.10.0": notes})

    def test_a_release_without_a_language_fails(self):
        english = "".join(NOTES).replace("play_notes_de", "play_notes_fr")
        docs = self.folder({"release-notes-0.4.0.md": english})
        with self.assertRaises(ValueError):
            bundle(docs)

    def test_a_required_version_without_notes_fails(self):
        docs = self.folder({"release-notes-0.4.0.md": "".join(NOTES)})
        out = os.path.join(docs, "out", "whats_new.json")
        write_bundle("0.4.0", docs=docs, out=out)
        with self.assertRaises(ValueError):
            write_bundle("0.4.1", docs=docs, out=out)

    def test_the_bundled_file_is_current(self):
        with open(BUNDLE, encoding="utf-8") as f:
            held = f.read()
        self.assertEqual(
            held,
            bundle_text(bundle(os.path.join(ROOT, "docs"), ROOT)),
            "run python3 tool/whats_new.py --bundle",
        )


CHANGELOG = """# Changelog

## [0.4.0]

### Added

- The calendar explains itself ([obf-1248](https://github.com/paxel/oldbrainfix/issues/560)).
- Without a box ([obf-1249](https://github.com/paxel/oldbrainfix/issues/561)).

### Fixed

- Not linked ([obf-1167](https://github.com/paxel/oldbrainfix/issues/489)).

---
"""

BOXES = {
    "en": """<guide-box name="calendar" data-tickets="obf-1248 obf-1167">
<h2>Use your [calendar]</h2>
</guide-box>
<guide-box name="other" data-tickets="obf-1248">
<h2 id="own">Put Routines in</h2>
</guide-box>
""",
    "de": """<guide-box name="calendar" data-tickets="obf-1248">
<h2>Deinen Kalender nützen</h2>
</guide-box>
""",
}


class GuideLinksTest(unittest.TestCase):
    """What's new links each Added entry to its box of the guide (obf-1248)."""

    def root(self, changelog=CHANGELOG, older=None):
        root = tempfile.TemporaryDirectory()
        self.addCleanup(root.cleanup)
        files = {"CHANGELOG.md": changelog, "docs/release-notes-0.4.0.md": "".join(NOTES)}
        if older is not None:
            files["OLDER_CHANGES.md"] = older
        for lang, text in BOXES.items():
            files[f"site/{lang}/guide/routines-and-agenda.html"] = text
        for name, text in files.items():
            path = os.path.join(root.name, name)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w", encoding="utf-8") as f:
                f.write(text)
        return root.name

    def test_each_added_entry_links_its_boxes_in_the_language(self):
        root = self.root()
        self.assertEqual(
            guide_links(root, "0.4.0", "en"),
            [
                "routines-and-agenda#use-your-calendar Use your [calendar]",
                "routines-and-agenda#own Put Routines in",
            ],
        )
        self.assertEqual(
            guide_links(root, "0.4.0", "de"),
            ["routines-and-agenda#deinen-kalender-nuetzen Deinen Kalender nützen"],
        )

    def test_the_bundle_holds_the_links_beside_the_notes_word_for_word(self):
        root = self.root()
        notes = bundle(os.path.join(root, "docs"), root)["0.4.0"]
        self.assertEqual(
            notes,
            {
                "en": "Added\n• First thing.",
                "de": "Neu\n• Erstes Ding.",
                "guide:en": "routines-and-agenda#use-your-calendar Use your [calendar]\n"
                "routines-and-agenda#own Put Routines in",
                "guide:de": "routines-and-agenda#deinen-kalender-nuetzen Deinen Kalender nützen",
            },
        )

    def test_a_released_version_is_read_from_the_older_changes(self):
        root = self.root(changelog="# Changelog\n\n## [0.5.0]\n\n---\n", older=CHANGELOG)
        self.assertEqual(len(guide_links(root, "0.4.0", "en")), 2)

    def test_a_version_without_linked_entries_holds_its_notes_alone(self):
        root = self.root(changelog="# Changelog\n\n## [0.4.0]\n\n### Fixed\n\n- A fix.\n")
        self.assertEqual(
            bundle(os.path.join(root, "docs"), root)["0.4.0"],
            {"en": "Added\n• First thing.", "de": "Neu\n• Erstes Ding."},
        )

    def test_the_stores_text_has_no_links(self):
        self.assertEqual(whats_new("en", NOTES), "Added\n• First thing.")
