"""Check small reading labels on the default opaque surfaces. Custom artwork is outside this test."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parent.parent
DESIGN = ROOT / "Packages/StrandDesign/Sources/StrandDesign"
ANDROID = ROOT / "android/app/src/main/java/com/noop"


def luminance(rgb):
    # https://www.w3.org/TR/WCAG22/#dfn-relative-luminance
    def channel(pair):
        c = int(pair, 16) / 255
        return c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4

    r, g, b = (channel(rgb[i:i+2]) for i in (0, 2, 4))
    return .2126*r + .7152*g + .0722*b


def ratio(a, b):
    low, high = sorted([luminance(a), luminance(b)])
    return (high + .05) / (low + .05)


class CaptionContrastTests(unittest.TestCase):
    def check_surfaces(self, tokens, ink, backgrounds, theme):
        for name in backgrounds:
            with self.subTest(theme=theme, background=name):
                self.assertGreaterEqual(ratio(tokens[ink], tokens[name]), 4.5)

    def test_android_score_widgets(self):
        for name in ("NoopGlanceWidget", "NoopCompactGlanceWidget"):
            source = (ANDROID / "widget" / (name + ".kt")).read_text(encoding="utf-8")
            with self.subTest(name=name):
                self.assertEqual(re.findall(r'label = uiString\(R\.string\.l10n_noop_\w+_widget_(rest|charge|effort)_', source),
                                 ["charge", "effort", "rest"])
                self.assertIn("snap.effortText", source)
                self.assertIn("snap.effortMax", source)
                self.assertNotIn('"Connected"', source)
                self.assertIn("widget_score_out_of", source)

    def test_widget_light_and_dark_ink(self):
        palette = (ANDROID / "widget/WidgetTheme.kt").read_text(encoding="utf-8")
        pairs = dict((name, (dark, light)) for name, dark, light in
                     re.findall(r'val (\w+) = ColorProvider\(if \(dark\) Color\(0xFF(\w{6})\) else Color\(0xFF(\w{6})\)\)', palette))
        for ink in ("primary", "secondary", "charge", "effort", "rest"):
            for scheme in (0, 1):
                with self.subTest(ink=ink, scheme=scheme):
                    self.assertIn(ink, pairs)
                    self.assertGreaterEqual(ratio(pairs[ink][scheme], pairs["surface"][scheme]), 4.5)

    def test_iphone_score_labels_use_the_tested_ink(self):
        view = (ROOT / "Strand/Liquid/LiquidTodayView.swift").read_text(encoding="utf-8").split("struct HeroScoreCell:")[1]
        for caption in ("caption", "subcaption"):
            block = view.split("Text(" + caption + ")", 1)[1].split(".lineLimit", 1)[0]
            self.assertIn("StrandPalette.readingCaption", block)

    def test_apple_reading_captions(self):
        source = (DESIGN / "NoopVisualStyle.swift").read_text(encoding="utf-8")
        for mode in ["light", "dark"]:
            colors = dict(re.findall(r'let (\w+) = Color\(.*?' + mode + r': "#(\w{6})"', source))
            self.check_surfaces(colors, "readingCaption", ["canvas", "surface", "surfaceTop", "surfaceBottom", "inset"], mode)

    def test_android_reading_captions(self):
        source = (ANDROID / "ui/PaletteTokens.kt").read_text(encoding="utf-8")
        for mode in ["Light", "Dark"]:
            body = source.split("val " + mode + "Tokens = PaletteTokens(", 1)[1].split("\n)", 1)[0]
            colors = dict(re.findall(r'(\w+) = Color\(0xFF(\w{6})\)', body))
            self.check_surfaces(colors, "readingCaption", ["surfaceBase", "surfaceOverlay", "surfaceRaised", "surfaceInset",
                                              "cardFillTop", "cardFillBottom"], mode)


if __name__ == "__main__":
    unittest.main()
