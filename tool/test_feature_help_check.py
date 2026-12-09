import os
import re
import tempfile
import unittest

from feature_help_check import (
    DESKTOP,
    PHONE,
    ROOT,
    added_entries,
    check,
    current_section,
    guide_boxes,
    marked_tips,
    slugify,
    tickets_of,
)

CHANGELOG = """# Changelog

## [1.1.0]

### Added

- The calendar explains itself
  on its page ([obf-1248](https://github.com/paxel/oldbrainfix/issues/560)).

### Changed

- Something else ([obf-1300](https://github.com/paxel/oldbrainfix/issues/600)).

---

## [1.0.1] - 2026-12-06

### Added

- Released, never checked ([obf-1231](https://github.com/paxel/oldbrainfix/issues/558)).
"""

PHONE_SOURCE = """// tip for obf-1111 outside the manifest
final Map<String, List<SpotlightItem>> spotlightManifest = {
  'calendar': [
    // tip for obf-1248: the Calendar page.
    SpotlightItem('calendar-agenda', (t) => t.spotCalendarAgenda),
  ],
};
// tip for obf-1112 after it
"""

DESKTOP_SOURCE = """pub const MANIFEST: &[Screen] = &[
    Screen {
        id: ALL_ROUTINES,
        tips: &[
            // tip for obf-1248: Export.
            Tip {
                id: "all-routines-export",
            },
        ],
    },
];
"""

BOX = """<guide-box name="calendar" data-tickets="obf-1167 obf-1248">
<h2>Use your calendar</h2>
</guide-box>
"""


class FeatureHelpCheckTest(unittest.TestCase):
    def tree(self, changelog=CHANGELOG, phone=PHONE_SOURCE, desktop=DESKTOP_SOURCE, boxes=None):
        root = tempfile.TemporaryDirectory()
        self.addCleanup(root.cleanup)
        boxes = {"en": BOX, "de": BOX} if boxes is None else boxes
        files = {"CHANGELOG.md": changelog, PHONE: phone, DESKTOP: desktop}
        for lang in ("en", "de"):
            files[os.path.join("site", lang, "guide", "routines-and-agenda.html")] = boxes.get(lang, "")
        for name, text in files.items():
            path = os.path.join(root.name, name)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w", encoding="utf-8") as f:
                f.write(text)
        return root.name

    def test_only_the_current_versions_added_entries_are_read(self):
        entries = added_entries(current_section(CHANGELOG))
        self.assertEqual(len(entries), 1)
        self.assertTrue(entries[0].startswith("The calendar explains itself on its page"))
        self.assertEqual(tickets_of(entries[0]), ["obf-1248"])

    def test_a_feature_with_both_tips_and_both_boxes_passes(self):
        self.assertEqual(check(self.tree()), [])

    def test_a_version_without_added_entries_passes(self):
        self.assertEqual(check(self.tree(changelog="# Changelog\n\n## [1.1.0]\n\n---\n")), [])

    def test_a_missing_phone_tip_fails(self):
        failures = check(self.tree(phone=PHONE_SOURCE.replace("obf-1248", "obf-1249")))
        self.assertEqual(len(failures), 1)
        self.assertIn("a tip on the phone", failures[0])

    def test_a_missing_desktop_tip_fails(self):
        failures = check(self.tree(desktop=DESKTOP_SOURCE.replace("obf-1248", "obf-1249")))
        self.assertEqual(len(failures), 1)
        self.assertIn("a tip on the desktop", failures[0])

    def test_a_missing_box_in_one_language_fails(self):
        failures = check(self.tree(boxes={"en": BOX}))
        self.assertEqual(len(failures), 1)
        self.assertIn("site/de/guide/", failures[0])

    def test_an_added_entry_without_a_ticket_fails(self):
        changelog = CHANGELOG.replace(
            "([obf-1248](https://github.com/paxel/oldbrainfix/issues/560))", "(#560)"
        )
        failures = check(self.tree(changelog=changelog))
        self.assertEqual(len(failures), 1)
        self.assertIn("without its ticket", failures[0])

    def test_only_the_marker_inside_the_manifest_counts(self):
        self.assertEqual(marked_tips(PHONE_SOURCE, "final Map", "};"), {"obf-1248"})
        # A ticket named in passing is no marker.
        loose = PHONE_SOURCE.replace("// tip for obf-1248:", "// obf-1248:")
        self.assertEqual(marked_tips(loose, "final Map", "};"), set())

    def test_one_marker_may_name_several_tickets(self):
        both = PHONE_SOURCE.replace("tip for obf-1248", "tip for obf-1248, obf-1250")
        self.assertEqual(marked_tips(both, "final Map", "};"), {"obf-1248", "obf-1250"})

    def test_a_box_gives_each_of_its_tickets_its_page_and_anchor(self):
        root = self.tree()
        self.assertEqual(
            guide_boxes(root, "en"),
            [
                ("obf-1167", "routines-and-agenda", "use-your-calendar", "Use your calendar"),
                ("obf-1248", "routines-and-agenda", "use-your-calendar", "Use your calendar"),
            ],
        )

    def test_an_authored_id_is_the_anchor(self):
        authored = BOX.replace("<h2>", '<h2 id="own">')
        root = self.tree(boxes={"en": authored, "de": authored})
        self.assertEqual(guide_boxes(root, "en")[0][2], "own")

    def test_anchors_are_those_of_the_guide_text_both_apps_bundle(self):
        # Every box of the guide, its page and anchor as
        # tool/site/guide-text.js wrote them into the cores' guide text.
        path = os.path.join(ROOT, "packages", "oldbrainfix_core", "lib", "src", "guide_text.dart")
        with open(path, encoding="utf-8") as f:
            bundled = set(re.findall(r"\(oldbrainfix://guide/([a-z0-9-]+)#([a-z0-9-]+)\)", f.read()))
        box = re.compile(r"<guide-box\b[^>]*>[\s\S]*?<h2\b([^>]*)>([\s\S]*?)</h2>")
        ours = set()
        for lang in ("en", "de"):
            folder = os.path.join(ROOT, "site", lang, "guide")
            for name in os.listdir(folder):
                if name.endswith(".html"):
                    with open(os.path.join(folder, name), encoding="utf-8") as f:
                        for m in box.finditer(f.read()):
                            own = re.search(r'\sid\s*=\s*"([^"]*)"', m.group(1))
                            ours.add((name[:-5], own.group(1) if own else slugify(m.group(2))))
        self.assertTrue(bundled)
        self.assertEqual(ours, bundled)

    def test_the_repository_passes(self):
        self.assertEqual(check(), [])


if __name__ == "__main__":
    unittest.main()
