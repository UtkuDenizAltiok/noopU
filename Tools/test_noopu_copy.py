"""Cross-check the printed score names in the app and its independent widget bundle."""
from pathlib import Path
import json
import re
import unittest
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parent.parent
APPLE = ROOT / "Strand/Resources/Localizable.xcstrings"
WIDGET = ROOT / "StrandiOSWidgets/Localizable.xcstrings"
RES = ROOT / "android/app/src/main/res"
LANGS = "en de es fr it pl pt-PT ru zh-Hans zh-Hant".split()


def unit(entries, text, language):
    return entries[text]["localizations"][language]["stringUnit"]["value"]


class ScoreCopyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.apple = json.loads(APPLE.read_text(encoding="utf-8"))["strings"]
        cls.widget = json.loads(WIDGET.read_text(encoding="utf-8"))["strings"]

    def test_widget_translates_all_copy_and_preserves_voiceover_values(self):
        for phrase, entry in self.widget.items():
            with self.subTest(phrase=phrase):
                self.assertEqual(set(entry["localizations"]), set(LANGS))
                for language in LANGS:
                    text = unit(self.widget, phrase, language)
                    self.assertTrue(text.strip())
                    self.assertEqual(re.findall("%(?:@|lld)", phrase), re.findall("%(?:@|lld)", text))

    def test_score_names_match_the_home_screen_in_every_locale(self):
        for lang in LANGS:
            folder = {"en": "values", "pt-PT": "values-pt-rPT", "zh-Hans": "values-zh"}.get(lang, "values-" + lang)
            android = {} if lang == "zh-Hant" else {
                entry.get("name"): entry.text for entry in ET.parse(RES / folder / "strings.xml").findall("string")
            }
            if android:
                for key in ("widget_description", "widget_compact_description"):
                    positions = [android[key].index(unit(self.widget, word, lang)) for word in ("Charge", "Effort", "Rest")]
                    self.assertEqual(positions, sorted(positions), (key, lang))
                scale = unit(self.widget, "%@ out of %lld", lang).replace("%@", "%1$s").replace("%lld", "%2$d")
                self.assertEqual(android["widget_score_out_of"], scale, lang)
            for key in ["Charge", "Effort", "Rest"]:
                with self.subTest(locale=lang, score=key):
                    word = unit(self.apple, key, lang)
                    self.assertEqual(unit(self.widget, key, lang), word)
                    if not android:
                        continue
                    for prefix in ["today_metric_", "trends_"]:
                        self.assertEqual(android[prefix + key.lower()], word)
                    captions = [val for name, val in android.items() if "glance_widget_" + key.lower() + "_" in name]
                    self.assertGreaterEqual(len(captions), 2)
                    self.assertEqual(set(captions), {word.upper()})

    def test_iphone_and_widget_keep_the_brand_and_stable_identifiers(self):
        config = (ROOT / "project.yml").read_text(encoding="utf-8")
        for block in ("NOOPiOS", "NOOPiOSWidgets"):
            section = config.split("  " + block + ":\n", 1)[1].split("\n  NOOP", 1)[0]
            self.assertIn("CFBundleDisplayName: noopU", section)
            self.assertIn("PRODUCT_BUNDLE_IDENTIFIER: $(BUNDLE_ID_PREFIX).noop", section)
        self.assertIn("PRODUCT_BUNDLE_IDENTIFIER: $(BUNDLE_ID_PREFIX).noop.widgets", config)


if __name__ == "__main__":
    unittest.main()
